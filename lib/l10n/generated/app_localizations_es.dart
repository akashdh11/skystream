// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Spanish Castilian (`es`).
class AppLocalizationsEs extends AppLocalizations {
  AppLocalizationsEs([String locale = 'es']) : super(locale);

  @override
  String get appTitle => 'SkyStream';

  @override
  String get languageName => 'Español';

  @override
  String get home => 'Inicio';

  @override
  String get search => 'Buscar';

  @override
  String get explore => 'Explorar';

  @override
  String get exploreAnime => 'Explorar anime';

  @override
  String get library => 'Biblioteca';

  @override
  String get settings => 'Ajustes';

  @override
  String get extensions => 'Extensiones';

  @override
  String get retry => 'Reintentar';

  @override
  String get factoryReset => 'Restablecer todo';

  @override
  String get startupError => 'Error de inicio';

  @override
  String get general => 'General';

  @override
  String get recordWatchHistory => 'Historial de visualización';

  @override
  String get fullScreenMode => 'Pantalla completa';

  @override
  String get defaultHomeScreen => 'Pantalla de inicio predeterminada';

  @override
  String get player => 'Reproductor';

  @override
  String get defaultPlayer => 'Reproductor predeterminado';

  @override
  String get leftGesture => 'Gesto izquierdo';

  @override
  String get rightGesture => 'Gesto derecho';

  @override
  String get doubleTapToSeek => 'Doble toque para avanzar o retroceder';

  @override
  String get swipeToSeek => 'Deslizar para avanzar o retroceder';

  @override
  String get seekDuration => 'Duración del salto';

  @override
  String get defaultResizeMode => 'Modo de escalado predeterminado';

  @override
  String get hardwareDecoding => 'Decodificación por hardware';

  @override
  String get network => 'Red';

  @override
  String get dnsOverHttps => 'DNS sobre HTTPS';

  @override
  String get dohProvider => 'Proveedor DoH';

  @override
  String get githubProxy => 'Proxy de GitHub';

  @override
  String get githubProxySubtitle =>
      'Enruta las descargas de extensiones a través de jsDelivr para evitar bloqueos del proveedor.';

  @override
  String get manageExtensions => 'Gestionar extensiones';

  @override
  String get resetDataKeepExtensions =>
      'Restablecer datos (mantener extensiones)';

  @override
  String get developer => 'Desarrollador';

  @override
  String get developerOptions => 'Opciones de desarrollador';

  @override
  String get about => 'Acerca de';

  @override
  String get version => 'Versión';

  @override
  String get openSourceLicences => 'Licencias de código abierto';

  @override
  String get openSourceLicencesSubtitle =>
      'SkyStream es software libre bajo la GNU GPL v3';

  @override
  String get appLegalese =>
      'Copyright © 2025–2026 Colaboradores de SkyStream.\nSkyStream es software libre: puedes redistribuirlo y modificarlo según los términos de la Licencia Pública General de GNU, versión 3. Se ofrece SIN NINGUNA GARANTÍA. Su código fuente está en github.com/akashdh11/skystream.';

  @override
  String get enabled => 'Activado';

  @override
  String get disabled => 'Desactivado';

  @override
  String get discord => 'Discord';

  @override
  String get discordSubtitle => 'Únete a nuestro servidor';

  @override
  String get telegram => 'Telegram';

  @override
  String get telegramSubtitle => 'Únete a nuestro canal';

  @override
  String developedBy(String name) {
    return 'Desarrollado por $name';
  }

  @override
  String get system => 'Sistema';

  @override
  String get dark => 'Oscuro';

  @override
  String get light => 'Claro';

  @override
  String get later => 'Más tarde';

  @override
  String get updateNow => 'Actualizar ahora';

  @override
  String get save => 'Guardar';

  @override
  String get cancel => 'Cancelar';

  @override
  String get close => 'Cerrar';

  @override
  String get delete => 'Eliminar';

  @override
  String get viewDetails => 'Ver detalles';

  @override
  String get clearAll => 'Limpiar todo';

  @override
  String get all => 'Todo';

  @override
  String get none => 'Ninguno';

  @override
  String get confirmDownload => 'Confirmar descarga';

  @override
  String get downloadNow => 'Descargar ahora';

  @override
  String get downloadUnavailable => 'Descarga no disponible';

  @override
  String get selectAnotherSource => 'Seleccionar otra fuente';

  @override
  String get watchHistoryCleared => 'Historial de visualización limpiado';

  @override
  String get downloadingUpdate => 'Descargando actualización…';

  @override
  String updateAvailableTag(String tag) {
    return 'Actualización disponible: $tag';
  }

  @override
  String get selectProviderToStart => 'Selecciona un proveedor para empezar';

  @override
  String get continueWatching => 'Continuar viendo';

  @override
  String get noInternetConnection => 'Sin conexión a Internet';

  @override
  String get goToDownloads => 'Ir a descargas';

  @override
  String get selectProvider => 'Seleccionar proveedor';

  @override
  String get searchHint => 'Buscar películas, series…';

  @override
  String get recentSearches => 'Búsquedas recientes';

  @override
  String removeFromSearchHistory(String query) {
    return 'Eliminar “$query” del historial de búsqueda';
  }

  @override
  String get noResultsFound => 'No se encontraron resultados.';

  @override
  String get popularMovies => 'Películas populares';

  @override
  String get popularTVShows => 'Series populares';

  @override
  String get newMovies => 'Películas nuevas';

  @override
  String get newTVShows => 'Series nuevas';

  @override
  String get featuredMovies => 'Películas destacadas';

  @override
  String get featuredTVShows => 'Series destacadas';

  @override
  String get downloads => 'Descargas';

  @override
  String get bookmarks => 'Marcadores';

  @override
  String get noDownloadsYet => 'Aún no hay descargas';

  @override
  String get deleteAll => 'Eliminar todo';

  @override
  String get completed => 'Completado';

  @override
  String get statusFinished => 'Finalizado';

  @override
  String get statusFailed => 'Fallido';

  @override
  String get statusCanceled => 'Cancelado';

  @override
  String get statusPaused => 'Pausado';

  @override
  String get language => 'Idioma';

  @override
  String get english => 'Inglés';

  @override
  String get hindi => 'Hindi';

  @override
  String get kannada => 'Kannada';

  @override
  String get unknown => 'Desconocido';

  @override
  String get on => 'Encendido';

  @override
  String get off => 'Apagado';

  @override
  String get resetDataSubtitle =>
      'Borrar ajustes, marcadores e historial, mantener extensiones';

  @override
  String get factoryResetSubtitle =>
      'Eliminar todos los datos, ajustes y extensiones';

  @override
  String get developerOptionsSubtitle =>
      'Herramientas de depuración y reproducción local';

  @override
  String get loading => 'Cargando…';

  @override
  String get sec => 'seg';

  @override
  String get min => 'min';

  @override
  String playerRewindSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Retroceder $count segundos',
      one: 'Retroceder 1 segundo',
    );
    return '$_temp0';
  }

  @override
  String playerForwardSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Avanzar $count segundos',
      one: 'Avanzar 1 segundo',
    );
    return '$_temp0';
  }

  @override
  String get builtInPlayer => 'Reproductor integrado';

  @override
  String get customNotSet => 'Personalizado (no establecido)';

  @override
  String get left => 'Izquierdo';

  @override
  String get right => 'Derecho';

  @override
  String size(int size) {
    return 'Tamaño: $size';
  }

  @override
  String get background => 'Fondo';

  @override
  String get customDohUrlLabel => 'URL DoH personalizada';

  @override
  String get enterCustomDohUrl => 'Introduce tu propia URL DoH';

  @override
  String get resetDataDialogTitle => '¿Restablecer datos?';

  @override
  String get resetDataDialogContent =>
      'Se borrarán los ajustes, los marcadores y el historial. Las extensiones instaladas NO se eliminarán.';

  @override
  String get factoryResetDialogTitle => '¿Restablecer todo?';

  @override
  String get factoryResetDialogContent =>
      'Se eliminará TODO: marcadores, historial, ajustes y TODAS las extensiones. Esto no se puede deshacer.';

  @override
  String get synopsis => 'Sinopsis';

  @override
  String get noDescription => 'Sin descripción disponible.';

  @override
  String get videoAlreadyDownloadedPrompt =>
      'Este vídeo ya está descargado. ¿Qué prefieres hacer?';

  @override
  String get playNow => 'Reproducir ahora';

  @override
  String get upNext => 'A continuación';

  @override
  String get no => 'No';

  @override
  String get downloadPaused => 'Descarga pausada';

  @override
  String get downloading => 'Descargando';

  @override
  String get speed => 'Velocidad';

  @override
  String get remaining => 'Restante';

  @override
  String get resume => 'Reanudar';

  @override
  String get pause => 'Pausa';

  @override
  String get subtitles => 'Subtítulos';

  @override
  String get options => 'Opciones';

  @override
  String get noSubtitlesFound => 'No se encontraron subtítulos';

  @override
  String get playbackSpeed => 'Velocidad de reproducción';

  @override
  String get resetDelay => 'Restablecer retraso';

  @override
  String get resetToDefault => 'Restablecer';

  @override
  String get fontSize => 'Tamaño de fuente';

  @override
  String get textColor => 'Color del texto';

  @override
  String get backgroundColor => 'Color de fondo';

  @override
  String get searchSubtitleNameHint => 'Buscar subtítulo…';

  @override
  String removeRepoConfirm(String repoName) {
    return '¿Eliminar $repoName?';
  }

  @override
  String get addRepository => 'Añadir repositorio';

  @override
  String get installed => 'Instalado';

  @override
  String get repositories => 'Repositorios';

  @override
  String get install => 'Instalar';

  @override
  String installFromThisRepositoryTitle(String pluginName) {
    return '¿Instalar $pluginName desde este repositorio?';
  }

  @override
  String installFromThisRepositoryMessage(
    String source,
    String version,
    String repoName,
  ) {
    return 'Tu copia viene de $source. Se sustituirá por la versión $version de $repoName, y a partir de entonces sus actualizaciones vendrán solo de $repoName.';
  }

  @override
  String get error => 'Error';

  @override
  String get ok => 'Aceptar';

  @override
  String get movies => 'Películas';

  @override
  String get series => 'Series';

  @override
  String get anime => 'Anime';

  @override
  String get liveStreams => 'TV en directo';

  @override
  String get debug => 'DEPURAR';

  @override
  String get startOver => 'Empezar de nuevo';

  @override
  String get goBack => 'Atrás';

  @override
  String get restartApp => 'Reiniciar la aplicación';

  @override
  String get resolving => 'Resolviendo…';

  @override
  String get downloaded => 'Descargado';

  @override
  String get download => 'Descargar';

  @override
  String get streamUrl => 'URL de transmisión';

  @override
  String get play => 'Reproducir';

  @override
  String pausedAt(String time) {
    return 'Pausado en $time';
  }

  @override
  String get confirmClearHistory =>
      '¿Estás seguro de que quieres eliminar todos los elementos del historial?';

  @override
  String seasonWithNumber(Object number) {
    return 'Temporada $number';
  }

  @override
  String get starting => 'Iniciando…';

  @override
  String percentWatched(int percent) {
    return '$percent% visto';
  }

  @override
  String get sub => 'Sub';

  @override
  String get dub => 'Dob';

  @override
  String playEpisode(String label, Object season, Object episode) {
    return '$label T$season E$episode';
  }

  @override
  String playEpisodeOnly(String label, int episode) {
    return '$label E$episode';
  }

  @override
  String get debugTools => 'Herramientas de depuración';

  @override
  String get playLocalVideo => 'Reproducir archivo de vídeo local';

  @override
  String get playLocalVideoSubtitle =>
      'Reproducir cualquier vídeo del dispositivo';

  @override
  String get streamUrlSubtitle => 'Reproducir desde URL';

  @override
  String get streamTorrent => 'Transmitir torrent';

  @override
  String get streamTorrentSubtitle => 'Seleccionar un archivo torrent local';

  @override
  String get enterVideoUrlHint =>
      'Introduce la URL del vídeo (http, magnet, etc.)';

  @override
  String get networkStream => 'Transmisión de red';

  @override
  String removedFromHistory(String title) {
    return 'Eliminado $title del historial';
  }

  @override
  String get custom => 'Personalizado';

  @override
  String get removeFromHistory => 'Eliminar del historial';

  @override
  String get live => 'DIRECTO';

  @override
  String get volume => 'Volumen';

  @override
  String get decrease => 'Reducir';

  @override
  String get increase => 'Aumentar';

  @override
  String get brightness => 'Brillo';

  @override
  String get fit => 'Ajustar';

  @override
  String get zoom => 'Zoom';

  @override
  String get stretch => 'Estirar';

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
    return 'Seleccionar fuente para $playerName';
  }

  @override
  String get goToExtensions => 'Ir a extensiones';

  @override
  String get availableSources => 'Fuentes disponibles';

  @override
  String get seasons => 'Temporadas';

  @override
  String get episodes => 'Episodios';

  @override
  String get selectSourceToPlay =>
      'Elige una fuente en “Fuentes disponibles” para reproducir.';

  @override
  String episodeCountOnly(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString Episodios',
      one: '1 Episodio',
    );
    return '$_temp0';
  }

  @override
  String get noEpisodesFound => 'No se encontraron episodios';

  @override
  String get local => 'Local';

  @override
  String get remote => 'Remoto';

  @override
  String get torrent => 'Torrent';

  @override
  String get unlock => 'Desbloquear';

  @override
  String get lock => 'Bloquear';

  @override
  String get sources => 'Fuentes';

  @override
  String get tracks => 'Pistas';

  @override
  String get content => 'Contenido';

  @override
  String get stats => 'Estadísticas';

  @override
  String get resize => 'Redimensionar';

  @override
  String get next => 'Siguiente';

  @override
  String get previous => 'Anterior';

  @override
  String get pip => 'PiP';

  @override
  String get rotate => 'Rotar';

  @override
  String get windowed => 'Ventana';

  @override
  String get fullscreen => 'Pantalla completa';

  @override
  String get movieDetails => 'Detalles de la película';

  @override
  String get showDetails => 'Detalles de la serie';

  @override
  String get tagline => 'Eslogan';

  @override
  String get status => 'Estado';

  @override
  String get releaseDate => 'Fecha de estreno';

  @override
  String get firstAirDate => 'Fecha de primera emisión';

  @override
  String get originalLanguage => 'Idioma original';

  @override
  String get originCountry => 'País de origen';

  @override
  String get budgetLabel => 'Presupuesto';

  @override
  String get revenueLabel => 'Recaudación';

  @override
  String get paused => 'Pausado';

  @override
  String get watched => 'Visto';

  @override
  String get watching => 'Viendo';

  @override
  String get lastWatched => 'Visto recientemente';

  @override
  String get movie => 'Película';

  @override
  String get director => 'Director';

  @override
  String get creator => 'Creador';

  @override
  String get showMore => 'Leer más';

  @override
  String get showLess => 'Ver menos';

  @override
  String get viewAll => 'Ver todo';

  @override
  String get serverError => 'Error del servidor. Inténtalo de nuevo más tarde.';

  @override
  String get generalError => 'Algo salió mal. Por favor, inténtalo de nuevo.';

  @override
  String get skip => 'Omitir';

  @override
  String get skipIntro => 'Saltar intro';

  @override
  String get skipOutro => 'Saltar créditos';

  @override
  String get skipRecap => 'Saltar resumen';

  @override
  String get goLive => 'En directo';

  @override
  String get dismiss => 'Cerrar';

  @override
  String get trying => 'Intentando';

  @override
  String get failed => 'Fallido';

  @override
  String get selected => 'Seleccionado';

  @override
  String get playing => 'Reproduciendo';

  @override
  String get pending => 'Pendiente';

  @override
  String get openSubtitles => 'OpenSubtitles';

  @override
  String get subDl => 'SubDL';

  @override
  String get subSource => 'SubSource';

  @override
  String get unmeteredQualityPreference =>
      'Preferencia de calidad con Wi-Fi o cable';

  @override
  String get mobileQualityPreference => 'Preferencia de calidad móvil';

  @override
  String get anyNoPreference => 'Cualquiera (sin preferencia)';

  @override
  String get accounts => 'Cuentas';

  @override
  String get connectionFailed => 'Error de conexión';

  @override
  String get username => 'Nombre de usuario';

  @override
  String get password => 'Contraseña';

  @override
  String get apiKey => 'Clave API';

  @override
  String get email => 'Correo electrónico';

  @override
  String get openSubtitlesAuthSubtitle =>
      'Ingrese sus credenciales para límites más altos y subtítulos sin anuncios.';

  @override
  String get subDlAuthSubtitle =>
      'Ingrese su clave API de SubDL directamente o extráigala usando sus credenciales.';

  @override
  String get subSourceAuthSubtitle =>
      'SubSource funciona por defecto, pero puede añadir una clave API oficial para mejorar la fiabilidad.';

  @override
  String get qualityNotGuaranteed =>
      'La calidad no está garantizada. Las fuentes se ordenan según esta preferencia, y las que ofrecen varias calidades se reproducen en esta o en la más cercana por debajo. Todo depende de lo que ofrezca el proveedor.';

  @override
  String get keepSourcesOriginalOrder =>
      'Mantener orden original de las fuentes';

  @override
  String get openLink => 'Abrir enlace';

  @override
  String get diagnostics => 'Diagnósticos';

  @override
  String get viewLogs => 'Ver registros';

  @override
  String get viewLogsSubtitle => 'Ver actividad y errores de la aplicación';

  @override
  String get clearCache => 'Limpiar la caché de imágenes y vídeos';

  @override
  String get clearCacheSubtitle =>
      'Libera el espacio que ocupan las imágenes y los vídeos en caché';

  @override
  String get clearCacheDialogTitle => '¿Limpiar la caché?';

  @override
  String get clearCacheDialogContent =>
      'Se eliminarán las imágenes y los vídeos en caché. Tus descargas, tus ajustes, tu historial y tus extensiones se conservan.';

  @override
  String get clearCacheNow => 'Limpiar caché';

  @override
  String get cacheCleared => 'Caché limpiada';

  @override
  String get calculating => 'Calculando…';

  @override
  String get playerControls => 'Controles del reproductor';

  @override
  String get playerControlsSubtitle =>
      'Muestra u oculta los botones del reproductor';

  @override
  String get showPip => 'Botón de imagen en imagen';

  @override
  String get showResize => 'Botón de redimensionar';

  @override
  String get showRotate => 'Botón de rotación';

  @override
  String get showPlaybackSpeed => 'Botón de velocidad de reproducción';

  @override
  String get showVolume => 'Botón de volumen';

  @override
  String get showEpisodeNavigation =>
      'Botones de episodio anterior y siguiente';

  @override
  String get playerNothingToPlay => 'No hay nada que reproducir.';

  @override
  String playerCouldNotLoadSources(String error) {
    return 'No se pudieron cargar las fuentes: $error';
  }

  @override
  String get playerResolutionCancelled => 'Cancelado.';

  @override
  String get playerNoStreamsFound => 'No se encontraron fuentes.';

  @override
  String get playerDrmWidevine =>
      'Esta fuente usa el DRM Widevine, que necesita un módulo de licencia que este reproductor no tiene.';

  @override
  String get playerDrmPlayReady =>
      'Esta fuente usa el DRM PlayReady, que necesita un módulo de licencia que este reproductor no tiene.';

  @override
  String get playerDrmLicenceServer =>
      'Esta fuente necesita una clave de descifrado de un servidor de licencias, y el servidor no envió ninguna que sirva.';

  @override
  String get playerDrmUnknown =>
      'Esta fuente está cifrada y no se recibió ninguna clave de descifrado que sirva.';

  @override
  String playerPlaybackFailed(String error) {
    return 'Error de reproducción: $error';
  }

  @override
  String playerNoSourcesPlayable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Ninguna de las $count fuentes se pudo reproducir.',
      one: 'La única fuente no se pudo reproducir.',
    );
    return '$_temp0';
  }

  @override
  String playerNoSourcesPlayableWithReason(int count, String reason) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Ninguna de las $count fuentes se pudo reproducir: $reason',
      one: 'La única fuente no se pudo reproducir: $reason',
    );
    return '$_temp0';
  }

  @override
  String get playerPreparingTorrent => 'Preparando torrent…';

  @override
  String playerTorrentPeers(
    int connected,
    int total,
    String speed,
    String loaded,
  ) {
    return '$connected/$total pares · $speed · $loaded descargados';
  }

  @override
  String get playerReasonTorrentNotPrepared => 'no se pudo preparar el torrent';

  @override
  String get playerReasonNoPlayableAddress =>
      'la fuente no tiene una dirección válida';

  @override
  String get playerReasonLiveFeedDropped =>
      'la emisión en directo se cortó varias veces';

  @override
  String get playerReasonStreamEndedEarly => 'el vídeo terminó antes de tiempo';

  @override
  String get playerReasonPlaybackError => 'error de reproducción';

  @override
  String get playerReasonSourceStoppedResponding =>
      'la fuente dejó de responder';

  @override
  String get playerReasonSourceNeverStarted => 'la fuente no llegó a empezar';

  @override
  String get playerReasonNetworkDropped => 'se cortó la red';

  @override
  String get playerSourceReachable => 'Accesible';

  @override
  String get playerReasonStreamEndedBeforePlaying =>
      'el vídeo terminó antes de reproducirse';

  @override
  String playerFinished(String title) {
    return 'Has terminado “$title”';
  }

  @override
  String get playerReconnecting => 'Reconectando…';

  @override
  String get playerWaitingForNetwork => 'Esperando conexión…';

  @override
  String get torrentStats => 'Estadísticas del torrent';

  @override
  String get original => 'Original';

  @override
  String playerTrackNumber(int id) {
    return 'Pista $id';
  }

  @override
  String get subtitleDelay => 'Retraso de subtítulos';

  @override
  String get playerSourceRestoredPrevious =>
      'No se pudo reproducir esa fuente. Se ha vuelto a la anterior.';

  @override
  String get playerTorrentFileNotReady =>
      'Ese archivo aún no está listo para reproducirse.';

  @override
  String get torrentFiles => 'Archivos del torrent';

  @override
  String get audio => 'Audio';

  @override
  String get noAudioTracksReported => 'No se detectaron pistas de audio';

  @override
  String get loadSubtitleFile => 'Cargar archivo de subtítulos';

  @override
  String get searchSubtitlesOnline => 'Buscar en línea';

  @override
  String get subtitleLanguage => 'Idioma de los subtítulos';

  @override
  String subtitleSearchFailed(String error) {
    return 'Error en la búsqueda: $error';
  }

  @override
  String get subtitleSearchPrompt =>
      'Busca un título para encontrar sus subtítulos.';

  @override
  String get noSubtitlesFoundTryAnother =>
      'No se encontraron subtítulos. Prueba con otro título o idioma, o comprueba la conexión.';

  @override
  String get seedsPeers => 'Semillas / Pares';

  @override
  String get subtitleAppearanceNote =>
      'Los cambios se ven al momento. Mientras se reproduce un vídeo, también puedes hacerlos en Estilo de subtítulos, en la pestaña Subtítulos del reproductor.';

  @override
  String get textSize => 'Tamaño del texto';

  @override
  String get subtitleTextColour => 'Color del texto';

  @override
  String get resetSubtitleAppearance =>
      'Restablecer el aspecto de los subtítulos';

  @override
  String get resetSubtitleAppearanceSubtitle =>
      'Vuelve al texto blanco de tamaño 22';

  @override
  String get subtitlePreviewSample => 'Papá pingüino añoró té, maíz y atún';

  @override
  String get colorWhite => 'Blanco';

  @override
  String get colorYellow => 'Amarillo';

  @override
  String get colorCyan => 'Cian';

  @override
  String get colorGreen => 'Verde';

  @override
  String get colorMagenta => 'Magenta';

  @override
  String get colorRed => 'Rojo';

  @override
  String get colorBlack => 'Negro';

  @override
  String get colorDarkGrey => 'Gris oscuro';

  @override
  String get subtitleStyle => 'Estilo de subtítulos';

  @override
  String get subtitleBackgroundOpacity => 'Opacidad del fondo';

  @override
  String get subtitleOutline => 'Contorno';

  @override
  String get subtitleOutlineNone => 'Ninguno';

  @override
  String get subtitleOutlineThin => 'Fino';

  @override
  String get subtitleOutlineNormal => 'Normal';

  @override
  String get subtitleOutlineThick => 'Grueso';

  @override
  String get subtitlePosition => 'Posición';

  @override
  String get subtitlePositionBottom => 'Abajo';

  @override
  String subtitlePositionRaised(int percent) {
    return '+$percent%';
  }

  @override
  String get subtitleBold => 'Negrita';

  @override
  String get subtitleFont => 'Tipo de letra';

  @override
  String get subtitleFontDefault => 'Predeterminado';

  @override
  String get subtitleFontSerif => 'Con serifa';

  @override
  String get subtitleFontMonospace => 'Monoespaciado';

  @override
  String get subtitleTextOpacity => 'Opacidad del texto';

  @override
  String subtitlePercent(int percent) {
    return '$percent%';
  }

  @override
  String get subtitleEncoding => 'Codificación';

  @override
  String get subtitleEncodingAuto => 'Automática';

  @override
  String get subtitleEncodingCentralEuropean => 'Centroeuropea';

  @override
  String get subtitleEncodingCyrillic => 'Cirílica';

  @override
  String get subtitleEncodingWestern => 'Occidental';

  @override
  String get subtitleEncodingGreek => 'Griega';

  @override
  String get subtitleEncodingTurkish => 'Turca';

  @override
  String get subtitleEncodingHebrew => 'Hebrea';

  @override
  String get subtitleEncodingArabic => 'Árabe';

  @override
  String get subtitleEncodingBaltic => 'Báltica';

  @override
  String get subtitleEncodingVietnamese => 'Vietnamita';

  @override
  String get stepperDecrease => 'Reducir';

  @override
  String get stepperIncrease => 'Aumentar';

  @override
  String get playerNowPlaying => 'Reproduciendo ahora';

  @override
  String get playerQualityFilterDropped =>
      'Ninguna fuente coincide con tu preferencia de calidad, así que se muestran todas.';

  @override
  String playerSeeders(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count semillas',
      one: '$count semilla',
    );
    return '$_temp0';
  }

  @override
  String get playerFiles => 'Archivos';

  @override
  String playerSeasonEpisode(int season, int episode) {
    return 'T$season E$episode';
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
  String get audioDelay => 'Retraso de audio';

  @override
  String get subtitleSearchTitleFallback =>
      'No hay resultados para el ID de este título. Se muestran los que coinciden por nombre.';

  @override
  String get subtitleSearchSeasonFallback =>
      'No hay subtítulos para este episodio. Estos son de toda la temporada, así que fíjate en el número de episodio del nombre del archivo.';

  @override
  String get sourcesSearching => 'Buscando en los scrapers…';

  @override
  String get sourcesEmptyFiltered =>
      'Ninguna fuente coincide con los filtros actuales.';

  @override
  String get sourcesEmptyAllFailed =>
      'Todos los scrapers fallaron. Comprueba tu conexión o actualízalos.';

  @override
  String sourcesEmptySomeFailed(int failed, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      failed,
      locale: localeName,
      other: 'Fallaron $failed de $total scrapers.',
      one: 'Falló $failed de $total scrapers.',
    );
    return 'No se encontraron fuentes. $_temp0';
  }

  @override
  String get sourcesEmptyNothingFound =>
      'Ninguno de tus scrapers tiene este título.';

  @override
  String get subtitleDefault => 'Subtítulos predeterminados';

  @override
  String get subtitleDefaultAuto => 'Automático';

  @override
  String get subtitleDefaultAutoDetail =>
      'El vídeo empieza con los subtítulos que elija la fuente, o con los de tu idioma de subtítulos si los ofrece.';

  @override
  String get subtitleDefaultOffDetail =>
      'El vídeo empieza sin subtítulos. Puedes activarlos en el menú Subtítulos del reproductor.';

  @override
  String get audioLanguage => 'Idioma del audio';

  @override
  String get audioLanguageAuto => 'Automático';

  @override
  String get audioLanguageAutoDetail =>
      'El vídeo empieza con el audio que elija la fuente.';

  @override
  String get networkBuffer => 'Búfer de red';

  @override
  String playerGettingLinks(String plugin) {
    return 'Obteniendo fuentes de $plugin…';
  }

  @override
  String get playerSourceChecking => 'Comprobando…';

  @override
  String get playerSourceOpening => 'Abriendo…';

  @override
  String get playerSourceNotChecked => 'Sin comprobar';

  @override
  String get playerReasonNoAnswer => 'el enlace no respondió';

  @override
  String get playerSourceUnplayable => 'No reproducible';

  @override
  String get playerSourceCannotSeek => 'No deja saltar';

  @override
  String get playerSourceNotVideo => 'No es un vídeo';

  @override
  String get nuvioPlugins => 'Plugins de Nuvio';

  @override
  String get stremioAddons => 'Complementos Stremio';

  @override
  String get addonSourcesSearchTooltip => 'Buscar entre las fuentes';

  @override
  String get addonSourcesCloseSearchTooltip => 'Cerrar búsqueda';

  @override
  String get addonSourcesSearchHint => 'Complemento, proveedor, calidad…';

  @override
  String get cloudStream => 'CloudStream';

  @override
  String get searchTagSkyStream => 'SkyStream';

  @override
  String get searchTagStremio => 'Stremio';

  @override
  String get searchTagNuvio => 'Nuvio';

  @override
  String get cloudStreamExtensions => 'Extensiones de CloudStream';

  @override
  String get cloudStreamExtensionsSubtitle =>
      'Instala y gestiona extensiones de CloudStream (.cs3)';

  @override
  String get cloudStreamOn =>
      'Los proveedores de las extensiones instaladas aparecen en Inicio, en la búsqueda y en la lista de proveedores.';

  @override
  String get cloudStreamOff =>
      'Desactivado: las extensiones de CloudStream no se cargan y sus proveedores no aparecen en ninguna parte. No se desinstala nada.';

  @override
  String cloudStreamUpdatesAvailable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count actualizaciones disponibles',
      one: '$count actualización disponible',
    );
    return '$_temp0';
  }

  @override
  String get cloudStreamRemove => 'Eliminar';

  @override
  String cloudStreamProviders(String names) {
    return 'Proveedores: $names';
  }

  @override
  String get cloudStreamUpdate => 'Actualizar';

  @override
  String cloudStreamUninstalled(String name) {
    return 'Se eliminó $name';
  }

  @override
  String get clearanceVerify => 'Verificar';

  @override
  String checksCheckingAll(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Verificación automática en $count sitios…',
      one: 'Verificación automática en $count sitio…',
    );
    return '$_temp0';
  }

  @override
  String checksNeedYou(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sitios te necesitan',
      one: '$count sitio te necesita',
    );
    return '$_temp0';
  }

  @override
  String checksCleared(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count verificados',
      one: '$count verificado',
    );
    return '$_temp0';
  }

  @override
  String checksChecking(int count) {
    return '$count en verificación';
  }

  @override
  String checksFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count no se pudieron verificar',
      one: '$count no se pudo verificar',
    );
    return '$_temp0';
  }

  @override
  String checksOpening(String site) {
    return 'Abriendo la verificación de $site…';
  }

  @override
  String get checksVerifyAll => 'Verificar todos';

  @override
  String get checksShow => 'Mostrar los sitios';

  @override
  String get checksHide => 'Ocultar los sitios';

  @override
  String get checkStateNeedsYou => 'Necesita una verificación rápida tuya';

  @override
  String get checkStateCleared => 'Verificado';

  @override
  String get checkStateSearchingAgain => 'Verificado · buscando de nuevo…';

  @override
  String get checkStateUnreachable => 'No se pudo acceder al sitio';

  @override
  String get checkStateBlocked => 'Bloqueado por el sitio; prueba sin VPN';

  @override
  String checkStateSentElsewhere(String host) {
    return 'El sitio envía el navegador a $host; puede que haya que actualizar la extensión';
  }

  @override
  String get checkStateStillNotCleared => 'Aún sin verificar';

  @override
  String get checkStateOutdated =>
      'Actualiza Android System WebView para pasar la verificación de este sitio';

  @override
  String get checkStateTooOld =>
      'El navegador de este dispositivo es demasiado antiguo para la verificación de este sitio';

  @override
  String get checkStateIneffective =>
      'Se superó la verificación, pero este sitio sigue rechazando a SkyStream. Inténtalo de nuevo en unos minutos.';

  @override
  String get checkStateKeepsAsking =>
      'Este sitio pide la verificación una y otra vez. Prueba más tarde o sin VPN.';

  @override
  String get checkUpdateWebView => 'Actualizar';

  @override
  String get checkAskAgain => 'Volver a preguntar';

  @override
  String get checkQuietNote => 'No se abrirá por sí sola';

  @override
  String checkMovedFrom(String site) {
    return 'antes en $site';
  }

  @override
  String get checkCloudStreamExtension => 'Una extensión de CloudStream';

  @override
  String checkLineChecking(String site, int seconds) {
    return 'Verificación automática en $site… $seconds s';
  }

  @override
  String checkLineNeedsYou(String site) {
    return '$site necesita una verificación rápida';
  }

  @override
  String get extensionSheetCantShow =>
      'Esta parte aún no se puede mostrar en SkyStream.';

  @override
  String get extensionSheetClose => 'Cerrar';

  @override
  String get extensionSheetForceClose => 'Forzar cierre';

  @override
  String get extensionSheetMore => 'Más';

  @override
  String extensionSheetError(String error) {
    return 'Error de la extensión: $error';
  }

  @override
  String get extensionSheetFieldHint => 'Escribe aquí';

  @override
  String get extensionCopied => 'Copiado';

  @override
  String get extensionOpenLink => 'Abrir enlace';

  @override
  String get swipeAgainToBoost =>
      'Desliza otra vez hacia arriba para pasar del 100%';

  @override
  String get showStatusOngoing => 'En emisión';

  @override
  String get showStatusCompleted => 'Finalizado';

  @override
  String get comingSoon => 'Próximamente';

  @override
  String episodeAirsOn(String date) {
    return 'Se emite el $date';
  }

  @override
  String seasonNumberAndName(Object number, String name) {
    return 'Temporada $number: $name';
  }

  @override
  String castLine(String names) {
    return 'Reparto: $names';
  }

  @override
  String get actorRoleMain => 'Principal';

  @override
  String get actorRoleSupporting => 'Secundario';

  @override
  String get actorRoleBackground => 'Extra';

  @override
  String get playerQuality => 'Calidad';

  @override
  String get playerQualityAuto => 'Automática';

  @override
  String playerQualityAutoPlaying(String height) {
    return 'Automática · $height';
  }

  @override
  String get networkBufferAuto => 'Automático (recomendado)';

  @override
  String get networkBufferAutoHint =>
      'Se ajusta a cada vídeo según su tasa de bits y la memoria de este dispositivo.';

  @override
  String get devQoeLog => 'Registro de QoE';

  @override
  String get devQoeLogSubtitle =>
      'Escribe los tiempos de reproducción en el registro de la app';

  @override
  String get playerGoLive => 'Ir al directo';

  @override
  String playerBehindLive(String time) {
    return '$time por detrás del directo';
  }

  @override
  String devDisplayReadout(int width, int height, String ratio) {
    return 'Pantalla: $width × $height dp a $ratio×';
  }

  @override
  String get windowMinimize => 'Minimizar';

  @override
  String get windowMaximize => 'Maximizar';

  @override
  String get windowRestore => 'Restaurar';

  @override
  String get windowStayOnTop => 'Mantener encima';

  @override
  String get menuWindow => 'Ventana';

  @override
  String get menuStayOnTop => 'Mantener encima';

  @override
  String get menuDisableStayOnTop => 'No mantener encima';

  @override
  String get migrationTitle => 'Actualizando tu biblioteca';

  @override
  String get migrationBody =>
      'Esto pasa una sola vez tras una actualización. Tu historial, tus marcadores, tus descargas y tus ajustes se conservan.';

  @override
  String migrationProgress(int step, int steps) {
    return 'Paso $step de $steps';
  }

  @override
  String get migrationStalled =>
      'La actualización de tu biblioteca no terminó las dos últimas veces.';

  @override
  String get storageNewerTitle =>
      'Esta biblioteca es de una versión más nueva de SkyStream';

  @override
  String get storageNewerBody =>
      'Instala la última versión de SkyStream para abrirla. No se ha cambiado nada en este dispositivo.';

  @override
  String get safeStartNotice =>
      'SkyStream se inició sin extensiones tras dos inicios fallidos.';

  @override
  String get extensionsOffThisLaunch =>
      'Las extensiones están desactivadas esta vez porque la app no se inició bien. Se cargarán de nuevo la próxima vez.';

  @override
  String get checkForUpdates => 'Buscar actualizaciones';

  @override
  String get addAddon => 'Añadir complemento';

  @override
  String get switchOn => 'Activar';

  @override
  String get switchOff => 'Desactivar';

  @override
  String get catalogLastCheckFailed => 'Su última comprobación falló';

  @override
  String get catalogErrorNotARepository => 'Esa dirección no es un repositorio';

  @override
  String get catalogErrorUnreachable => 'No se pudo acceder';

  @override
  String get catalogErrorNeedsPerson =>
      'Su sitio pide una verificación: ábrelo y complétala';

  @override
  String get catalogErrorTooLarge => 'Es demasiado grande para cargarlo';

  @override
  String get catalogErrorBadArchive => 'La descarga no es un plugin válido';

  @override
  String get catalogErrorIncompatible =>
      'No funciona con esta versión de la app';

  @override
  String get catalogErrorAlreadyAdded => 'Ya está añadido';

  @override
  String get catalogErrorSystemOff => 'Activa antes CloudStream';

  @override
  String get catalogErrorNotListed => 'Su repositorio ya no lo incluye';

  @override
  String get catalogErrorNameClash =>
      'Dos de sus scrapers tienen el mismo nombre de archivo';

  @override
  String get catalogErrorUnexpected => 'Algo salió mal';

  @override
  String get repositoryGeneric => 'Repositorio';

  @override
  String get addonGeneric => 'Complemento';

  @override
  String extensionsNewRepositoriesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count repositorios nuevos',
      one: '$count repositorio nuevo',
    );
    return '$_temp0';
  }

  @override
  String get searchNoExtensions => 'Añade extensiones para buscar en ellas';

  @override
  String get searchSectionLoadFailed => 'No se pudo cargar';

  @override
  String get extensionFailedTimeout => 'Tardó demasiado en responder';

  @override
  String get extensionFailedCheck => 'Su sitio pide una verificación';

  @override
  String get extensionFailedOffline => 'No se pudo conectar';

  @override
  String get extensionCutShort => 'Se detuvo antes de responder';

  @override
  String get titleMissing =>
      'La extensión de este título no está instalada o está desactivada';

  @override
  String get titleExtensionFailed => 'Su extensión no se pudo cargar';

  @override
  String get titleWaiting => 'Esperando a que se cargue su extensión';

  @override
  String get titleNotDescribed =>
      'Ningún complemento pudo describir este título';

  @override
  String get noStreamsFound => 'No se encontraron fuentes';

  @override
  String get checkingDebrid => 'Consultando debrid…';

  @override
  String get titleNeedsTmdbKey => 'Este título necesita una clave de TMDB';

  @override
  String get titleTmdbKeyRefused => 'TMDB rechazó la clave';

  @override
  String get titleNoDetails => 'No hay detalles de este título';

  @override
  String get titleNotLinked =>
      'Este anime no está vinculado a TMDB, así que no se pueden encontrar fuentes';

  @override
  String get gridEmpty => 'No hay nada que mostrar aquí';

  @override
  String get gridLoadFailed => 'No se pudo cargar esta lista';

  @override
  String get gridMoreFailed => 'No se pudo cargar más';

  @override
  String get gridUnavailable => 'Esta lista no está disponible';

  @override
  String get chooseProvider => 'Elegir proveedor';

  @override
  String get homeFirstRunTitle => 'Añade un proveedor para empezar';

  @override
  String get homeFirstRunBody =>
      'SkyStream no incluye contenido. Lo traen los proveedores de los repositorios que añadas.';

  @override
  String get homeStepAddRepository => 'Añade un repositorio';

  @override
  String get homeStepInstallProvider => 'Instala un proveedor';

  @override
  String get homeSelectBody =>
      'Elige un proveedor para llenar Inicio o instala uno en Extensiones.';

  @override
  String get homeNothingTitle => 'No hay nada en Inicio';

  @override
  String get homeNothingBody =>
      'Aquí no se muestra ningún proveedor. Elige uno o busca algo en Explorar.';

  @override
  String get exploreTitles => 'Explorar títulos';

  @override
  String homeUnavailableTitle(String provider) {
    return '$provider no está disponible';
  }

  @override
  String get homeUnavailableBody =>
      'Puede que se haya eliminado o desactivado, o que no se haya podido cargar. Sigue elegido para Inicio.';

  @override
  String homeLoadFailedTitle(String provider) {
    return 'No se pudo cargar $provider';
  }

  @override
  String get youreOffline => 'No tienes conexión';

  @override
  String get wifiSignInTitle => 'Esta red Wi-Fi pide iniciar sesión';

  @override
  String get wifiSignInBody => 'No se cargará nada hasta que inicies sesión.';

  @override
  String get wifiSignInOpen => 'Acceder al Wi-Fi';

  @override
  String get wifiSignInNotOpened =>
      'No se pudo abrir la página de inicio de sesión. Abre los ajustes de Wi-Fi de tu dispositivo.';

  @override
  String homeProviderEmpty(String provider) {
    return '$provider no tiene nada que mostrar';
  }

  @override
  String get homeOfflineSaved => 'Sin conexión · títulos de la última vez';

  @override
  String get homeUpdateFailedSaved =>
      'No se actualizó · títulos de la última vez';

  @override
  String get homeOneProviderAtATime =>
      'Inicio muestra los títulos de un proveedor a la vez';

  @override
  String get homeShowNothing => 'No mostrar nada en Inicio';

  @override
  String get searchProviders => 'Buscar proveedores';

  @override
  String get addToBookmarks => 'Añadir a marcadores';

  @override
  String get removeFromBookmarks => 'Eliminar de marcadores';

  @override
  String get bookmarkAddFailed => 'No se pudo añadir a marcadores';

  @override
  String get moreOptions => 'Más opciones';

  @override
  String get keyHintEnter => 'Enter';

  @override
  String get keyHintDelete => 'Del';

  @override
  String homeSlidePosition(int number, int count) {
    return '$number de $count';
  }

  @override
  String get homePauseSlideshow => 'Pausar presentación';

  @override
  String get homePlaySlideshow => 'Reanudar presentación';

  @override
  String get homeMoreInfo => 'Más información';

  @override
  String get viewDetailsAction => 'Ver detalles';

  @override
  String get clearWatchHistoryTitle =>
      '¿Limpiar el historial de visualización?';

  @override
  String get clearWatchHistoryBody =>
      'Todo lo que has visto se eliminará de Historial y de Continuar viendo. Los marcadores y las descargas se conservan.';

  @override
  String homeMinutesLeft(int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: 'Quedan $minutes min',
      one: 'Queda $minutes min',
    );
    return '$_temp0';
  }

  @override
  String get homeLiveChannel => 'Canal en directo';

  @override
  String get removeFromHistoryAction => 'Eliminar del historial';

  @override
  String get removeFromTraktAction => 'Eliminar de Trakt';

  @override
  String get syncedFromTrakt => 'Sincronizado desde Trakt';

  @override
  String removeFromTraktTitle(String title) {
    return '¿Eliminar “$title” de Trakt?';
  }

  @override
  String get removeFromTraktBody =>
      'Se eliminará su progreso de tu cuenta de Trakt, en todos los dispositivos que se sincronizan con ella. El historial de este dispositivo se conserva.';

  @override
  String get syncedRemoveFailed => 'No se pudo eliminar de Trakt';

  @override
  String searchResultsFor(String query) {
    return 'Resultados de “$query”';
  }

  @override
  String get searchScopeAll => 'Todos los proveedores';

  @override
  String searchOnlyProvider(String provider) {
    return 'Solo $provider';
  }

  @override
  String get searchClearQuery => 'Limpiar búsqueda';

  @override
  String get searchChipPending => '…';

  @override
  String get searchChipNone => '· nada';

  @override
  String get searchChipFailed => 'falló';

  @override
  String get searchChipFailedRetry => 'falló · Reintentar';

  @override
  String searchChipCutShortRetry(int count) {
    return '$count · Reintentar';
  }

  @override
  String searchChipLabelResults(String provider, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count resultados',
      one: '$count resultado',
    );
    return '$provider, $_temp0';
  }

  @override
  String searchChipLabelSearching(String provider) {
    return '$provider, buscando';
  }

  @override
  String searchChipLabelNone(String provider) {
    return '$provider, no se encontró nada';
  }

  @override
  String searchChipLabelFailed(String provider) {
    return '$provider, no se pudo buscar';
  }

  @override
  String searchChipLabelFailedRetry(String provider) {
    return '$provider, no se pudo buscar. Reintentar';
  }

  @override
  String searchChipLabelCutShortRetry(String provider, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count resultados',
      one: '$count resultado',
    );
    return '$provider, $_temp0 hasta ahora. Reintentar';
  }

  @override
  String searchSectionResults(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count resultados',
      one: '$count resultado',
    );
    return '$_temp0';
  }

  @override
  String get searchTypeLive => 'En directo';

  @override
  String searchHitCaption(String type, String year) {
    return '$type · $year';
  }

  @override
  String get searchIdleTitle => 'Busca en tus proveedores';

  @override
  String searchNoResultsFor(String query) {
    return 'Sin resultados para “$query”';
  }

  @override
  String get searchAllProviders => 'Buscar en todos';

  @override
  String get searchFailedTitle => 'La búsqueda no funcionó';

  @override
  String get searchSuggestions => 'Sugerencias';

  @override
  String get searchClearRecents => 'Limpiar';

  @override
  String get searchClearRecentsTitle => '¿Limpiar las búsquedas recientes?';

  @override
  String get searchClearRecentsBody =>
      'Se eliminarán de Buscar y también de la búsqueda de Explorar.';

  @override
  String searchFillSuggestion(String title) {
    return 'Poner “$title” en el campo de búsqueda';
  }

  @override
  String get clearRecentSearches => 'Limpiar búsquedas recientes';

  @override
  String get searchBackClears => 'Atrás limpia la búsqueda';

  @override
  String get letterGridSpace => 'Espacio';

  @override
  String get letterGridBackspace => 'Borrar';

  @override
  String get letterGridKeyboard => 'Teclado del sistema';

  @override
  String get exploreFilters => 'Filtros';

  @override
  String exploreFiltersActive(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count activos',
      one: '$count activo',
    );
    return 'Filtros, $_temp0';
  }

  @override
  String get exploreGenre => 'Género';

  @override
  String get exploreYear => 'Año';

  @override
  String get exploreRating => 'Puntuación';

  @override
  String get exploreTitleLanguage => 'Idioma del título';

  @override
  String get exploreAnyGenre => 'Cualquier género';

  @override
  String get exploreAnyYear => 'Cualquier año';

  @override
  String get exploreAnyRating => 'Cualquier puntuación';

  @override
  String exploreRatingAtLeast(int rating) {
    return '$rating+ estrellas';
  }

  @override
  String exploreLanguageChip(String language) {
    return 'Idioma: $language';
  }

  @override
  String exploreTitleLanguageChip(String language) {
    return 'Títulos: $language';
  }

  @override
  String get exploreClear => 'Limpiar';

  @override
  String get exploreDone => 'Listo';

  @override
  String get exploreRemoveFilter => 'Quitar filtro';

  @override
  String get exploreTitleRomaji => 'Romaji';

  @override
  String get exploreTitleNative => 'Nativo';

  @override
  String get exploreTrendingTvShows => 'Series en tendencia';

  @override
  String get exploreAiringToday => 'Se emiten hoy';

  @override
  String get exploreAnimeTrending => 'Tendencias del momento';

  @override
  String get exploreAnimeAiredRecently => 'Estrenos recientes';

  @override
  String get exploreAnimeTopSeason => 'Lo mejor de la temporada';

  @override
  String get exploreAnimeBestLastSeason => 'Lo mejor de la temporada pasada';

  @override
  String get exploreNeedsTmdbKey =>
      'La página Explorar necesita una clave de TMDB';

  @override
  String get exploreNeedsTmdbKeyHint =>
      'Las películas y series vienen de TMDB. Anime y Stremio no necesitan clave.';

  @override
  String get exploreRowFailed => 'No se pudo cargar esta fila';

  @override
  String get exploreLoadFailed => 'No se pudo cargar Explorar';

  @override
  String exploreRated(String score) {
    return '★ $score';
  }

  @override
  String get titleTmdbUnreachable =>
      'No se pudo conectar con TMDB, así que no se pueden encontrar fuentes';

  @override
  String get sourcesCached => 'En caché';

  @override
  String get sourcesOpensApp => 'En otra app';

  @override
  String get libraryHistory => 'Historial';

  @override
  String get libraryNoDownloadsHint =>
      'Las películas y los episodios que descargues se ven aquí, incluso sin conexión.';

  @override
  String get libraryNoBookmarks => 'Aún no hay marcadores';

  @override
  String get libraryNoBookmarksHint =>
      'Añade un título a marcadores desde su página y aparecerá aquí.';

  @override
  String get libraryNoHistory => 'Aún no hay nada aquí';

  @override
  String get libraryNoHistoryHint => 'Lo que veas aparecerá aquí.';

  @override
  String get libraryDownloadsFailed => 'No se pudieron cargar tus descargas';

  @override
  String get libraryBookmarksFailed => 'No se pudieron cargar tus marcadores';

  @override
  String get libraryHistoryFailed => 'No se pudo cargar tu historial';

  @override
  String get bookmark => 'Marcador';

  @override
  String get settingsFullScreenLine =>
      'La app ocupa toda la pantalla y el reproductor usa su diseño para TV. Ideal para un PC conectado a un televisor.';

  @override
  String get settingsGeneralLine => 'Idioma, pestaña de inicio, historial';

  @override
  String get settingsSystemDefault => 'Predeterminado del sistema';

  @override
  String get settingsWatchHistoryOn => 'Se usa para Continuar viendo';

  @override
  String get searchChipSiteCheck => 'verificación';

  @override
  String searchChipLabelSiteCheck(String provider) {
    return '$provider, esperando la verificación antibots';
  }

  @override
  String get searchCheckStateChecking => 'Verificando automáticamente…';

  @override
  String get searchCheckStateOpening => 'Abriendo la verificación…';

  @override
  String get sourcesOpen => 'Abrir';

  @override
  String get sourcesPeerToPeer => 'P2P';

  @override
  String extensionFailedBlocked(String host) {
    return '$host bloqueó esta conexión; prueba sin VPN';
  }

  @override
  String extensionFailedHttp(String host, String status) {
    return '$host respondió con el error $status';
  }

  @override
  String get extensionNotHandled => 'No admite este tipo de título';

  @override
  String sourcesOfSystem(String system) {
    return 'Fuentes de $system';
  }

  @override
  String get sourcesAsking => 'Consultando complementos…';

  @override
  String get sourcesSearchingLinks => 'Buscando fuentes…';

  @override
  String sourcesFromAddons(int links, int addons) {
    String _temp0 = intl.Intl.pluralLogic(
      links,
      locale: localeName,
      other: '$links fuentes',
      one: '$links fuente',
    );
    String _temp1 = intl.Intl.pluralLogic(
      addons,
      locale: localeName,
      other: '$addons complementos',
      one: '$addons complemento',
    );
    return '$_temp0 de $_temp1';
  }

  @override
  String sourcesFound(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count fuentes encontradas',
      one: '$count fuente encontrada',
    );
    return '$_temp0';
  }

  @override
  String sourcesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count fuentes',
      one: '$count fuente',
    );
    return '$_temp0';
  }

  @override
  String sourcesCountUnavailable(int count, int unavailable) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count fuentes',
      one: '$count fuente',
    );
    String _temp1 = intl.Intl.pluralLogic(
      unavailable,
      locale: localeName,
      other: '$unavailable no disponibles',
      one: '$unavailable no disponible',
    );
    return '$_temp0, $_temp1';
  }

  @override
  String sourcesWorking(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count funcionan',
      one: '$count funciona',
    );
    return '$_temp0';
  }

  @override
  String sourcesWorkingUnavailable(int working, int unavailable) {
    String _temp0 = intl.Intl.pluralLogic(
      working,
      locale: localeName,
      other: '$working funcionan',
      one: '$working funciona',
    );
    String _temp1 = intl.Intl.pluralLogic(
      unavailable,
      locale: localeName,
      other: '$unavailable no disponibles',
      one: '$unavailable no disponible',
    );
    return '$_temp0, $_temp1';
  }

  @override
  String sourcesUnavailable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count no disponibles',
      one: '$count no disponible',
    );
    return '$_temp0';
  }

  @override
  String get sourcesTopPick => 'La mejor opción';

  @override
  String sourcesReady(int count) {
    return 'Listas para reproducir ($count)';
  }

  @override
  String get sourcesTested => 'Probadas';

  @override
  String get sourcesDirect => 'Directas';

  @override
  String get sourcesNoneForTitle => 'Sin fuentes para este título';

  @override
  String get sourcesWaiting => 'Esperando…';

  @override
  String sourcesBlocked(int status) {
    return 'Bloqueada ($status)';
  }

  @override
  String sourcesNotFound(int status) {
    return 'No encontrada ($status)';
  }

  @override
  String get sourcesUnreachable => 'Inaccesible';

  @override
  String get sourcesTimedOut => 'Tardó demasiado';

  @override
  String get sourcesClearFilters => 'Limpiar filtros';

  @override
  String get sourcesEmptyNoneOn =>
      'No hay ningún complemento ni scraper activado que busque fuentes. Añade uno en Extensiones.';

  @override
  String get sourcesEmptyNoId =>
      'Este título no tiene ID de TMDB ni de IMDb, así que no se pueden encontrar fuentes';

  @override
  String get sourcesEmptyNotHandledAddons =>
      'Ninguno de tus complementos tiene fuentes para este tipo de título.';

  @override
  String get sourcesEmptyNotHandledScrapers =>
      'Ninguno de tus scrapers tiene fuentes para este tipo de título.';

  @override
  String get sourcesEmptyNotHandledBoth =>
      'Ninguno de tus complementos ni scrapers tiene fuentes para este tipo de título.';

  @override
  String get sourcesEmptyNothingFoundAddons =>
      'Ningún complemento encontró fuentes para este título.';

  @override
  String get sourcesEmptyNothingFoundBoth =>
      'Ningún complemento ni scraper encontró fuentes para este título.';

  @override
  String get sourcesEmptyAllFailedAddons =>
      'Todos los complementos fallaron. Comprueba tu conexión o actualízalos.';

  @override
  String get sourcesEmptyAllFailedBoth =>
      'Todos los complementos y scrapers fallaron. Comprueba tu conexión o actualiza tus extensiones.';

  @override
  String sourcesEmptySomeFailedAddons(int failed, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      failed,
      locale: localeName,
      other: 'Fallaron $failed de $total complementos.',
      one: 'Falló $failed de $total complementos.',
    );
    return 'No se encontraron fuentes. $_temp0';
  }

  @override
  String sourcesEmptySomeFailedBoth(int failed, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      failed,
      locale: localeName,
      other: 'Fallaron $failed de $total complementos y scrapers.',
      one: 'Falló $failed de $total complementos y scrapers.',
    );
    return 'No se encontraron fuentes. $_temp0';
  }

  @override
  String get bookmarkRemoved => 'Eliminado de marcadores';

  @override
  String get libraryUndo => 'Deshacer';

  @override
  String get libraryCantOpen => 'Este título no se puede abrir desde aquí.';

  @override
  String get libraryRemoveFailed => 'No se pudo eliminar. Inténtalo de nuevo.';

  @override
  String get libraryStillLoading =>
      'Las extensiones aún se están cargando. Inténtalo de nuevo en un momento.';

  @override
  String get historyTitle => 'Historial de visualización';

  @override
  String get historyOff =>
      'El historial está desactivado, así que no se añade nada nuevo.';

  @override
  String get libraryDownloadQueue => 'Cola de descargas';

  @override
  String get libraryInProgress => 'En curso';

  @override
  String libraryCountDownloading(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString descargando';
  }

  @override
  String libraryCountQueued(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString en cola';
  }

  @override
  String libraryCountWaiting(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString en espera';
  }

  @override
  String libraryCountPaused(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString en pausa';
  }

  @override
  String libraryCountFailed(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString con error';
  }

  @override
  String libraryCountDone(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString terminados',
      one: '$countString terminado',
    );
    return '$_temp0';
  }

  @override
  String get libraryStatusQueued => 'En cola';

  @override
  String get libraryStatusStarting => 'Iniciando';

  @override
  String get libraryStatusWaiting => 'En espera';

  @override
  String get libraryReasonNoSpace => 'No hay espacio suficiente';

  @override
  String get libraryReasonConnection => 'Se perdió la conexión';

  @override
  String get libraryReasonNoAccess => 'Sin acceso a la carpeta';

  @override
  String get libraryReasonLink => 'El enlace ya no funciona';

  @override
  String get libraryReasonNoLink => 'No se encontró ninguna fuente';

  @override
  String get libraryFindsLink => 'Buscando un enlace nuevo';

  @override
  String get libraryReasonUnsupported => 'Este tipo no se puede guardar';

  @override
  String get libraryFileGone => 'Archivo no encontrado. Se movió o se eliminó.';

  @override
  String get libraryFileOutOfReach =>
      'No se puede acceder a su carpeta. ¿Está conectada la tarjeta o la unidad?';

  @override
  String libraryEpisodeNamed(String number, String name) {
    return '$number: $name';
  }

  @override
  String get libraryShowEpisodes => 'Mostrar episodios';

  @override
  String get libraryHideEpisodes => 'Ocultar episodios';

  @override
  String libraryArrived(String received, String total) {
    return '$received / $total';
  }

  @override
  String libraryArrivedAbout(String received, String total) {
    return '$received / unos $total';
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
    return 'Unos $size';
  }

  @override
  String get settingsGroupPreferences => 'Preferencias';

  @override
  String get settingsGroupApp => 'App';

  @override
  String get settingsSkystreamLine => 'Repositorios y sus extensiones';

  @override
  String get settingsNuvioLine => 'Scrapers que buscan fuentes';

  @override
  String get settingsStremioLine => 'Catálogos, fuentes y subtítulos';

  @override
  String get settingsAppLine => 'Opciones de desarrollador';

  @override
  String get settingsAboutLine => 'Desarrollador, comunidad, versión';

  @override
  String get settingsNotSaved =>
      'No se pudo guardar. El cambio dura hasta que cierres la app.';

  @override
  String get settingsSkystream => 'Proveedores de SkyStream';

  @override
  String get settingsApp => 'Datos y desarrollo';

  @override
  String sourceNumber(int number) {
    return 'Fuente $number';
  }

  @override
  String get librarySelect => 'Seleccionar';

  @override
  String librarySelectedCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString seleccionadas',
      one: '$countString seleccionada',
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

    return '$selectedString de $countString seleccionados';
  }

  @override
  String get librarySelectAll => 'Seleccionar todo';

  @override
  String get libraryDeselectAll => 'Deseleccionar todo';

  @override
  String get libraryCancelSelection => 'Cancelar selección';

  @override
  String get librarySelectDone => 'Listo';

  @override
  String get libraryDeleteSelected => 'Eliminar selección';

  @override
  String libraryDeleteCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Eliminar $countString';
  }

  @override
  String get libraryDeleteOne => '¿Eliminar esta descarga?';

  @override
  String libraryDeleteEpisodes(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '¿Eliminar $countString episodios?',
      one: '¿Eliminar $countString episodio?',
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
      other: '¿Eliminar $countString descargas?',
      one: '¿Eliminar $countString descarga?',
    );
    return '$_temp0';
  }

  @override
  String libraryDeleteOneBody(String name) {
    return '“$name” se eliminará de este dispositivo.';
  }

  @override
  String libraryDeleteManyBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Se eliminarán de este dispositivo.',
      one: 'Se eliminará de este dispositivo.',
    );
    return '$_temp0';
  }

  @override
  String libraryDeleteFrees(String size) {
    return 'Espacio que se libera: $size.';
  }

  @override
  String libraryDeletePartBody(String name) {
    return 'Se eliminará lo que ya se ha descargado de “$name”.';
  }

  @override
  String libraryDeletePartsBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Se eliminará la parte ya descargada de cada una.',
      one: 'Se eliminará la parte ya descargada.',
    );
    return '$_temp0';
  }

  @override
  String get libraryRemoveQuestion => '¿Eliminar de la lista?';

  @override
  String libraryRemoveGone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Sus archivos ya no están ahí.',
      one: 'Su archivo ya no está ahí.',
    );
    return '$_temp0';
  }

  @override
  String libraryRemoveOutOfReach(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Ahora no se puede acceder a sus archivos, así que se quedan donde están.',
      one: 'Ahora no se puede acceder a su archivo, así que se queda donde está.',
    );
    return '$_temp0';
  }

  @override
  String libraryRefusedOne(String name) {
    return 'No se pudo eliminar “$name”';
  }

  @override
  String libraryRefusedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'No se pudieron eliminar $count descargas',
      one: 'No se pudo eliminar $count descarga',
    );
    return '$_temp0';
  }

  @override
  String libraryRefusedBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Sus archivos se quedan donde están. ¿Eliminar solo de la lista?',
      one: 'Su archivo se queda donde está. ¿Eliminar solo de la lista?',
    );
    return '$_temp0';
  }

  @override
  String get libraryKeep => 'Conservar';

  @override
  String libraryStayOutOfReach(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count descargas siguen en la lista. Ahora no se puede acceder a sus carpetas.',
      one:
          '$count descarga sigue en la lista. Ahora no se puede acceder a su carpeta.',
    );
    return '$_temp0';
  }

  @override
  String libraryStayRefused(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count descargas no se pudieron eliminar y siguen en la lista.',
      one: '$count descarga no se pudo eliminar y sigue en la lista.',
    );
    return '$_temp0';
  }

  @override
  String get libraryRemoveLater =>
      'Aún no se puede eliminar. Inténtalo de nuevo en un momento.';

  @override
  String get libraryDeleted => 'Eliminado';

  @override
  String get libraryCancelDownload => 'Cancelar descarga';

  @override
  String get libraryCancelQuestion => '¿Cancelar esta descarga?';

  @override
  String libraryCancelBody(String size) {
    return 'Se eliminará la parte ya descargada ($size).';
  }

  @override
  String get libraryDownloadFailed => 'Descarga fallida';

  @override
  String libraryStartFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'No se pudieron iniciar $count descargas. Inténtalo de nuevo.',
      one: 'No se pudo iniciar la descarga. Inténtalo de nuevo.',
    );
    return '$_temp0';
  }

  @override
  String get libraryQueuedHint => 'Empezará cuando termine otra descarga.';

  @override
  String get libraryWaits => 'Continuará por sí sola.';

  @override
  String get libraryWaitsNetwork => 'Sin conexión. Continuará por sí sola.';

  @override
  String get libraryWaitsBusy =>
      'El sitio está saturado. Continuará por sí sola.';

  @override
  String get libraryOnlyWhileOpen =>
      'Solo se descarga mientras SkyStream está abierto.';

  @override
  String get libraryReasonTooLarge =>
      'Esta unidad no admite archivos de más de 4 GB';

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
  String get libraryTimeSoon => 'menos de 1 min';

  @override
  String get libraryPauseAll => 'Pausar todo';

  @override
  String get libraryResumeAll => 'Reanudar todo';

  @override
  String get libraryDownloadAgain => 'Descargar de nuevo';

  @override
  String get libraryWaitingNetwork => 'Sin conexión';

  @override
  String get libraryWaitingBusy => 'Sitio saturado';

  @override
  String libraryTimeLeft(String time) {
    return 'Restante: $time';
  }

  @override
  String get playerReasonUnsupported =>
      'este tipo de fuente no se reproduce en este dispositivo';

  @override
  String get homePreviousSlide => 'Título anterior';

  @override
  String get homeNextSlide => 'Título siguiente';

  @override
  String get bookmarkAdded => 'Añadido a marcadores';

  @override
  String syncedRemoved(String title) {
    return 'Se eliminó “$title” de Trakt';
  }

  @override
  String get exploreSource => 'Contenido de Explorar';

  @override
  String get exploreSourceMovies => 'Películas y series';

  @override
  String get exploreSourceMoviesFrom => 'Películas y series de TMDB';

  @override
  String get exploreSourceAnimeFrom => 'Anime de AniList';

  @override
  String exploreSourceNamed(String source) {
    return 'Contenido de Explorar: $source';
  }

  @override
  String get exploreFilterOn => 'filtro activo';

  @override
  String get searchProvidersNone => 'No se encontró ningún proveedor';

  @override
  String get homeRefresh => 'Recargar';

  @override
  String get exploreHeroFailed => 'No se pudieron cargar estos títulos';

  @override
  String get exploreNothingMatches => 'Nada coincide con estos filtros';

  @override
  String get exploreNothingHere => 'Aquí no hay nada por ahora';

  @override
  String get settingsGroupAccounts => 'Cuentas y red';

  @override
  String get settingsLinkElsewhere => 'Abre esta dirección en tu teléfono o PC';

  @override
  String get settingsLinkNotOpened => 'No se pudo abrir esta dirección';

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
    return 'Episodios $range';
  }

  @override
  String titleSpokenRating(String score) {
    return 'Puntuación: $score';
  }

  @override
  String titleSpokenMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count minutos',
      one: '$count minuto',
    );
    return '$_temp0';
  }

  @override
  String titleSpokenMinutesLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Quedan $count minutos',
      one: 'Queda $count minuto',
    );
    return '$_temp0';
  }

  @override
  String titlePlayerNotInstalled(String player) {
    return '$player no está instalado, así que se usó el reproductor integrado.';
  }

  @override
  String titlePlayerFailed(String player) {
    return '$player no pudo abrir esto, así que se usó el reproductor integrado.';
  }

  @override
  String titlePlayerMayFail(String player) {
    return 'Puede que $player no reproduzca esta fuente.';
  }

  @override
  String get sourcesRefresh => 'Recargar';

  @override
  String get sourcesDetails => 'Detalles';

  @override
  String get sourcesDetailsHide => 'Ocultar';

  @override
  String sourcesStatusAddons(int count) {
    return 'Estado de los complementos · $count';
  }

  @override
  String sourcesStatusScrapers(int count) {
    return 'Scrapers de Nuvio · $count';
  }

  @override
  String sourcesStatusBoth(int count) {
    return 'Complementos y scrapers · $count';
  }

  @override
  String sourcesTriedIds(String ids) {
    return 'ID probados: $ids';
  }

  @override
  String get sourcesCopy => 'Copiar';

  @override
  String get sourcesCopied => 'Diagnóstico copiado';

  @override
  String get sourcesWhy => '¿Por qué?';

  @override
  String get sourcesNoLink => 'Esta fuente no tiene un enlace válido.';

  @override
  String sourcesOpenFailed(String name) {
    return 'No se pudo abrir $name.';
  }

  @override
  String get seasonSpecials => 'Especiales';

  @override
  String get libraryNoticeRunning => 'Descargando';

  @override
  String get libraryNoticeFinished => 'Descargado';

  @override
  String get libraryNoticeStopped =>
      'Se detuvo. Abre SkyStream para continuar.';

  @override
  String playerNameAndState(String name, String state) {
    return '$name: $state';
  }

  @override
  String get watchParty => 'Ver en grupo';

  @override
  String get partyStart => 'Empezar a ver en grupo';

  @override
  String get partyAbout =>
      'Cada persona lo reproduce desde sus propias extensiones. Se comparten el minuto exacto, la pausa y el chat.';

  @override
  String get partyCode => 'Código para unirse';

  @override
  String get partyShare => 'Compartir';

  @override
  String partyInvitation(String title, String code) {
    return '¿Ves $title conmigo en SkyStream? Abre Ajustes, elige “Unirse con un código” y escribe $code.';
  }

  @override
  String get partyHere => 'Quién está aquí';

  @override
  String get partyInvite => 'Invitar';

  @override
  String get partyChat => 'Chat';

  @override
  String partyYou(String name) {
    return '$name (tú)';
  }

  @override
  String get partyGuest => 'Participante';

  @override
  String get partyHost => 'Quien organiza';

  @override
  String get partyReady => 'Todo listo';

  @override
  String get partyLooking => 'Buscando una fuente';

  @override
  String get partyNoSource => 'Sin fuentes';

  @override
  String get partyAway => 'Ausente';

  @override
  String get partyTogether => 'Empezar a la vez';

  @override
  String get partyHostStarts => 'La película la inicia quien organiza.';

  @override
  String get partyComeBack => 'Volver a la película';

  @override
  String get partyMissing =>
      'Ninguna de tus extensiones tiene este título. Elige una fuente por tu cuenta y se sincronizará con el resto.';

  @override
  String get partyByHand => 'Elige una fuente y se sincronizará con el resto.';

  @override
  String get partyEveryone => 'Cualquiera puede pausar';

  @override
  String get partyLeave => 'Salir del grupo';

  @override
  String get partyName => 'Tu nombre';

  @override
  String get partyJoin => 'Unirse con un código';

  @override
  String get partyJoinLine =>
      'Para ver algo a la vez con alguien que ha creado un grupo';

  @override
  String get partyJoinNow => 'Unirse';

  @override
  String get partyCodeWrong =>
      'El código tiene ocho caracteres, entre letras y números.';

  @override
  String get partyConnecting => 'Conectando…';

  @override
  String get partyAgain => 'Conectando de nuevo…';

  @override
  String get partyNotThere =>
      'Ningún grupo tiene este código. Puede que ya se haya cerrado.';

  @override
  String get partyFull => 'Este grupo está completo.';

  @override
  String get partyTooMany =>
      'Demasiados intentos. Inténtalo de nuevo dentro de una hora.';

  @override
  String get partyClosed =>
      'Ahora no se puede ver en grupo. Inténtalo más tarde.';

  @override
  String get partyOffline =>
      'No se puede conectar con el grupo. Comprueba tu conexión.';

  @override
  String get partyOver => 'El grupo se ha cerrado.';

  @override
  String get partyMessage => 'Mensaje';

  @override
  String get partySend => 'Enviar';

  @override
  String get partyNoMessages => 'Aún no hay mensajes';

  @override
  String partyPaused(String name) {
    return 'Pausa para todos: $name';
  }

  @override
  String get partyYouPaused => 'Has pausado para todos';

  @override
  String partyWaitingFor(String name) {
    return 'Esperando a $name';
  }

  @override
  String partyWaitingForMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Esperando a $count personas',
      one: 'Esperando a una persona',
    );
    return '$_temp0';
  }

  @override
  String partyPeople(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count personas aquí',
      one: 'Una persona aquí',
    );
    return '$_temp0';
  }

  @override
  String get partyOnlyHostPauses => 'Solo quien organiza puede pausar';

  @override
  String get partyOnlyHostJumps =>
      'Solo quien organiza puede retroceder o avanzar';

  @override
  String get partyOnlyHostPicks =>
      'Solo quien organiza puede elegir qué se reproduce';

  @override
  String get partyGoesOn => 'Sigues en el grupo.';

  @override
  String partySwitch(String title) {
    return 'Cambiar a $title';
  }

  @override
  String get partyNoSwitch =>
      'En este momento no se puede elegir otra película.';

  @override
  String playerOptionsSubtitles(String track) {
    return 'Opciones, subtítulos: $track';
  }

  @override
  String get playerSeekBar => 'Barra de progreso';

  @override
  String playerSpokenHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count horas',
      one: '$count hora',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count minutos',
      one: '$count minuto',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count segundos',
      one: '$count segundo',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenPlace(String time, String length) {
    return '$time de $length';
  }

  @override
  String get playerShowControls => 'Mostrar controles';

  @override
  String get playerNextEpisode => 'Siguiente episodio';

  @override
  String playerNextEpisodeIn(int count) {
    return 'Siguiente en $count s';
  }

  @override
  String playerNextStartsAfter(int count) {
    return 'Empieza automáticamente en $count segundos';
  }

  @override
  String playerNextSkips(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Se saltan $count episodios de relleno',
      one: 'Se salta $count episodio de relleno',
    );
    return '$_temp0';
  }

  @override
  String get settingsNotSavedUndone => 'No se pudo guardar.';

  @override
  String get settingsPlayerLine => 'Gestos, reproducción, calidad, botones';

  @override
  String get settingsPlayerGestures => 'Gestos táctiles';

  @override
  String get settingsPlayerPlayback => 'Reproducción';

  @override
  String get settingsPlayerControls => 'Controles';

  @override
  String get settingsMaximumVolume => 'Volumen máximo';

  @override
  String settingsVolumeLouder(int percent) {
    return '$percent% · más alto que el original';
  }

  @override
  String settingsVolumeNoBoost(int percent) {
    return '$percent% · sin amplificar';
  }

  @override
  String get settingsMaximumVolumeHelp =>
      'Por encima del 100%, el sonido es más alto que el original. Las películas que suenan bajo se oyen mejor; las que suenan alto pueden distorsionarse.';

  @override
  String get settingsQualityFilter => 'Modo del filtro de calidad';

  @override
  String get settingsQualityFilterAll => 'Mostrar todas (solo ordenar)';

  @override
  String get settingsQualityFilterAllLine =>
      'Las fuentes se ordenan según tu preferencia de calidad, pero no se oculta ninguna.';

  @override
  String get settingsQualityFilterHideBelow =>
      'Ocultar fuentes por debajo de la preferencia';

  @override
  String get settingsQualityFilterHideBelowLine =>
      'Solo se muestran fuentes con tu calidad preferida o una superior. Si no hay ninguna, se muestran todas.';

  @override
  String get settingsQualityFilterHideAbove =>
      'Ocultar fuentes por encima de la preferencia';

  @override
  String get settingsQualityFilterHideAboveLine =>
      'Solo se muestran fuentes con tu calidad preferida o una inferior (ahorro de datos). Si no hay ninguna, se muestran todas.';

  @override
  String get settingsQualityFilterNote =>
      'El límite de este filtro es tu preferencia de calidad (Wi-Fi o móvil).';

  @override
  String get settingsSubtitlesLine =>
      'Predeterminados, tamaño, color, posición';

  @override
  String get settingsSubtitlesAppearance => 'Aspecto';

  @override
  String get settingsSubtitlesPreview => 'Vista previa de los subtítulos';

  @override
  String get settingsNetworkLine => 'DNS sobre HTTPS, proxy de GitHub';

  @override
  String get settingsDnsLine =>
      'Consulta las direcciones de los sitios por una conexión cifrada, en toda la app y sus extensiones.';

  @override
  String settingsDnsSilent(String service) {
    return '$service · no responde, así que se usa el DNS de tu dispositivo';
  }

  @override
  String get settingsDnsAddressNeeded =>
      'Introduce una dirección que empiece por https://';

  @override
  String settingsDnsNoAnswer(String host) {
    return '$host no responde.';
  }

  @override
  String settingsDnsNotDns(String host) {
    return '$host responde, pero no como servidor de DNS sobre HTTPS.';
  }

  @override
  String settingsDnsRefused(String host) {
    return '$host se niega a responder a esta app.';
  }

  @override
  String settingsDnsBlocksAds(String host) {
    return '$host · bloquea anuncios';
  }

  @override
  String get settingsSaveAnyway => 'Guardar igualmente';

  @override
  String get libraryFolder => 'Carpeta de descargas';

  @override
  String get libraryFolderUsual => 'La carpeta Descargas de este dispositivo';

  @override
  String get libraryFolderOther => 'Otra carpeta';

  @override
  String get libraryFolderOtherHint =>
      'En una tarjeta, una unidad u otro lugar';

  @override
  String get libraryFolderNote =>
      'Los vídeos se guardan ahí, en una carpeta llamada Skystream. Lo que ya has descargado se queda donde está.';

  @override
  String get libraryFolderTrying => 'Comprobando si la app puede guardar ahí…';

  @override
  String get libraryFolderFull => 'No queda espacio en esa carpeta.';

  @override
  String get libraryFolderNotAllowed =>
      'La app no tiene permiso para guardar ahí. Puedes cambiarlo en los ajustes de tu dispositivo.';

  @override
  String get libraryFolderUnwritable =>
      'La app no puede guardar en esa carpeta. Elige otra.';

  @override
  String get libraryFolderGone =>
      'No se puede acceder a esa carpeta. ¿Sigue puesta su unidad o tarjeta?';

  @override
  String get libraryFolderNoWindow =>
      'Este dispositivo no tiene forma de elegir una carpeta.';

  @override
  String get libraryParallel => 'Descargas simultáneas';

  @override
  String libraryParallelCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count a la vez',
      one: 'De una en una',
    );
    return '$_temp0';
  }

  @override
  String get libraryConnections => 'Conexiones por descarga';

  @override
  String libraryConnectionsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count conexiones',
      one: 'Una conexión',
    );
    return '$_temp0';
  }

  @override
  String get libraryConnectionsNote =>
      'Con más conexiones puede ir más rápido. Algunos sitios solo permiten una.';

  @override
  String get searchMoviesAndShows => 'Películas y series';

  @override
  String searchIn(String what) {
    return 'Buscar en: $what';
  }

  @override
  String searchStatusProviders(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count proveedores',
      one: '$count proveedor',
    );
    return '$_temp0';
  }

  @override
  String searchStatusAnswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count respondieron',
      one: '$count respondió',
    );
    return '$_temp0';
  }

  @override
  String searchStatusAllAnswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'todos respondieron',
      one: 'respondió',
    );
    return '$_temp0';
  }

  @override
  String searchStatusFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count fallaron',
      one: '$count falló',
    );
    return '$_temp0';
  }

  @override
  String searchStatusSiteChecks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count verificaciones antibots',
      one: '$count verificación antibots',
    );
    return '$_temp0';
  }

  @override
  String get searchOneSearching => 'Buscando…';

  @override
  String get searchOneSiteCheck => 'Esperando la verificación antibots';

  @override
  String searchOneSoFar(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count resultados',
      one: '$count resultado',
    );
    return '$_temp0 hasta ahora';
  }

  @override
  String get gridAddonGone =>
      'Este complemento está desactivado o ya no está instalado';

  @override
  String get gridManageAddons => 'Ir a complementos';

  @override
  String get exploreSourceStremioFrom => 'Catálogos de tus complementos';

  @override
  String get exploreStremio => 'Explorar Stremio';

  @override
  String exploreAddonCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count complementos',
      one: '$count complemento',
    );
    return '$_temp0';
  }

  @override
  String exploreCatalogCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count catálogos',
      one: '$count catálogo',
    );
    return '$_temp0';
  }

  @override
  String get exploreNoStreams =>
      'Ninguno de tus complementos tiene fuentes todavía. Para reproducir algo, instala uno que las tenga.';

  @override
  String get exploreNoAddons => 'Aún no hay complementos';

  @override
  String get exploreNoAddonsHint =>
      'Instala Cinemeta para tener catálogos y luego un complemento que tenga fuentes.';

  @override
  String get exploreNoCatalogs => 'No hay catálogos que explorar';

  @override
  String get exploreNoCatalogsHint =>
      'Ninguno de tus complementos tiene catálogos. Cinemeta sí.';

  @override
  String get exploreCatalogsEmpty => 'Tus catálogos están vacíos ahora mismo';

  @override
  String get exploreSearchNone => 'No se encontraron resultados';

  @override
  String get exploreSearchNoneHint =>
      'Prueba con otro título o revisa cómo está escrito.';

  @override
  String homeCheckRunning(String site) {
    return 'Verificación automática en $site…';
  }

  @override
  String get playerPlaysFromStartOnly =>
      'Esta fuente no permite saltar. Solo se reproduce desde el principio.';

  @override
  String get playerMinuteMissing =>
      'En este vídeo falta un fragmento de cerca de un minuto.';

  @override
  String get playerSubtitlesNotLoaded =>
      'No se pudieron cargar estos subtítulos.';

  @override
  String get playerAudioNotPlayable =>
      'Esa pista de audio no se puede reproducir.';

  @override
  String get playerReasonUndecodable =>
      'este dispositivo no puede reproducir este formato de vídeo';

  @override
  String get settingsDefaultPlayerNote =>
      'El otro reproductor ya tiene que estar instalado. Lo que veas en él no se añade a tu historial.';

  @override
  String get settingsLinkQrCode => 'Código QR de esta dirección';

  @override
  String get accountSubtitleServices => 'Servicios de subtítulos';

  @override
  String get accountBuiltIn => 'Acceso integrado';

  @override
  String get accountOwnKey => 'Tu propia clave API';

  @override
  String get accountKeySaved => 'Clave API guardada';

  @override
  String get accountNotSet => 'Sin configurar';

  @override
  String accountSignedInAs(String name) {
    return 'Sesión iniciada como $name';
  }

  @override
  String accountSetUp(String service) {
    return '$service ya está configurado.';
  }

  @override
  String get accountKeyOptional => 'Clave API (opcional)';

  @override
  String get accountKeyNeeded => 'Introduce tu clave API.';

  @override
  String get accountBothOrNeither =>
      'Rellena el nombre y la contraseña, o ninguno de los dos.';

  @override
  String get accountShowPassword => 'Mostrar contraseña';

  @override
  String get accountCreate => 'Crear cuenta';

  @override
  String get accountGetKey => 'Obtener clave';

  @override
  String get accountSubDlFetch =>
      'O inicia sesión para obtener la clave. Tu contraseña no se guarda.';

  @override
  String accountKeyUnknown(String service) {
    return '$service no reconoce esta clave. Cópiala otra vez desde tu cuenta.';
  }

  @override
  String accountSignInRefused(String service) {
    return '$service no acepta este nombre o esta contraseña.';
  }

  @override
  String accountWithoutKey(String service) {
    return 'Esta cuenta de $service aún no tiene clave. Crea una en su sitio web.';
  }

  @override
  String accountNoAnswer(String service) {
    return '$service no responde. Comprueba tu conexión.';
  }

  @override
  String accountPause(String service) {
    return '$service pide una pausa. Inténtalo más tarde.';
  }

  @override
  String accountPauseMinutes(String service, int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: '$service pide una pausa. Inténtalo de nuevo en $minutes minutos.',
      one: '$service pide una pausa. Inténtalo de nuevo en un minuto.',
    );
    return '$_temp0';
  }

  @override
  String accountBlocked(String service) {
    return '$service respondió con una página web en vez de datos. Puede que tu red o una verificación antibots lo esté bloqueando. Prueba con otra red.';
  }

  @override
  String accountBlockedTryDns(String service) {
    return '$service respondió con una página web en vez de datos. Puede que tu red o una verificación antibots lo esté bloqueando. Prueba con otra red o activa DNS sobre HTTPS en Ajustes › Red.';
  }

  @override
  String accountUnreadable(String service) {
    return '$service dio una respuesta que SkyStream no entiende.';
  }

  @override
  String get accountUnprotected =>
      'El almacenamiento protegido de este equipo no admite las credenciales de SkyStream. Se guardan en el archivo de ajustes de la app, donde otros programas pueden leerlas.';

  @override
  String get settingsIntegrations => 'Integraciones y metadatos';

  @override
  String get settingsIntegrationsLine => 'Clave de TMDB, botones para saltar';

  @override
  String get settingsMetadata => 'Metadatos';

  @override
  String get settingsSkipping => 'Botones para saltar';

  @override
  String get settingsAnimeSkip => 'AnimeSkip';

  @override
  String get settingsAnimeSkipLine =>
      'Encuentra la intro y los créditos del anime · Beta';

  @override
  String get settingsIntroDb => 'IntroDB';

  @override
  String get settingsIntroDbLine => 'Encuentra la intro de las series · Beta';

  @override
  String get accountTmdbKey => 'Clave API de TMDB';

  @override
  String get accountTmdbNuvio => 'Se usa la clave de Nuvio';

  @override
  String get accountTmdbMissing =>
      'Sin configurar. La página Explorar y los pósteres necesitan una.';

  @override
  String get accountTmdbHelp =>
      'Las películas y series de Explorar, los pósteres y las descripciones vienen de TMDB. Tener tu propia clave es gratis.';

  @override
  String get accountTmdbLongToken =>
      'Este es el token de acceso largo de TMDB. Copia la clave API, que es más corta.';

  @override
  String get accountTmdbEnter => 'Introducir clave';

  @override
  String get accountNuvioTmdbKey => 'Eliminar la clave de TMDB de Nuvio';

  @override
  String get accountNuvioTmdbKeyLine =>
      'Se guardó antes para los plugins de Nuvio';

  @override
  String get accountNuvioTmdbRemove => '¿Eliminar la clave de TMDB de Nuvio?';

  @override
  String get accountNuvioTmdbRemoveBody =>
      'Los plugins de Nuvio usarán entonces la misma clave que el resto de la app.';

  @override
  String accountSignInEnded(String service) {
    return 'Tu sesión de $service ha terminado.';
  }

  @override
  String get accountSignInAgain =>
      'Inicia sesión de nuevo en Ajustes › Cuentas.';

  @override
  String get accountTrakt => 'Trakt';

  @override
  String get accountSimkl => 'Simkl';

  @override
  String get accountMyAnimeList => 'MyAnimeList';

  @override
  String get accountAniList => 'AniList';

  @override
  String get accountTracking => 'Seguimiento';

  @override
  String get accountSectionLine => 'Subtítulos, seguimiento, Debrid y más';

  @override
  String get accountConnected => 'Conectado';

  @override
  String get accountNotConnected => 'No conectado';

  @override
  String get accountEnded =>
      'Esta sesión ha terminado. Inicia sesión de nuevo.';

  @override
  String get accountStuck =>
      'SkyStream no puede leer las credenciales guardadas. Inténtalo de nuevo o vuelve a iniciar sesión.';

  @override
  String get accountStuckKeyring =>
      'SkyStream no puede leer las credenciales guardadas. Desbloquea tu llavero o vuelve a iniciar sesión.';

  @override
  String accountConnect(String service) {
    return 'Conectar $service';
  }

  @override
  String accountCodeHelpOpen(String service) {
    return 'Abre la página de $service y autoriza allí a SkyStream. El código se rellena solo.';
  }

  @override
  String get accountCodeHelpScan => 'O escanea el código QR con tu teléfono.';

  @override
  String get accountCodeHelpTv =>
      'Escanea el código QR con tu teléfono, o ve a la dirección en cualquier dispositivo y escribe el código. Luego autoriza allí a SkyStream.';

  @override
  String accountCodeOpen(String site) {
    return 'Abrir $site';
  }

  @override
  String get accountCodeCopy => 'Copiar código';

  @override
  String get accountCodeAsking => 'Obteniendo un código…';

  @override
  String accountCodeWaiting(String service) {
    return 'Esperando a $service…';
  }

  @override
  String accountCodeTrying(String service) {
    return '$service no responde. Reintentando…';
  }

  @override
  String accountCodeNoBrowser(String address) {
    return 'No se abrió ningún navegador. Ve a $address en cualquier dispositivo y escribe el código.';
  }

  @override
  String get accountCodeExpired => 'El código ha caducado.';

  @override
  String get accountCodeNew => 'Obtener código nuevo';

  @override
  String accountDeclined(String service) {
    return 'Rechazaste el acceso en $service.';
  }

  @override
  String accountReadOnly(String service) {
    return '$service solo dio permiso para leer, así que no se pudo enviar nada. Autoriza a SkyStream también a escribir.';
  }

  @override
  String accountWrongApp(String service) {
    return '$service no acepta esta versión de SkyStream. Puede que una actualización lo arregle.';
  }

  @override
  String get accountNotKept =>
      'Este dispositivo no pudo guardar las credenciales, así que el servicio no está conectado.';

  @override
  String get accountNoOwnBrowser =>
      'El navegador propio de SkyStream no se puede iniciar.';

  @override
  String get accountNoOwnBrowserWindows =>
      'El navegador propio de SkyStream no se puede iniciar. En Windows 10 necesita WebView2 Runtime de Microsoft.';

  @override
  String accountNotConnectedTitle(String service) {
    return 'No se pudo conectar tu cuenta de $service';
  }

  @override
  String accountIsConnected(String service) {
    return '$service está conectado.';
  }

  @override
  String get accountDisconnect => 'Desconectar';

  @override
  String accountDisconnectAsk(String service) {
    return '¿Desconectar $service?';
  }

  @override
  String accountDisconnectBody(String service) {
    return 'Lo que has visto se conserva en $service.';
  }

  @override
  String accountDisconnectWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count registros de lo que has visto aún no se han enviado y se perderán.',
      one: 'Un registro de lo que has visto aún no se ha enviado y se perderá.',
    );
    return '$_temp0';
  }

  @override
  String accountEndedTitle(String service) {
    return 'Tu sesión de $service ha terminado';
  }

  @override
  String accountStuckTitle(String service) {
    return 'SkyStream no puede leer tus credenciales de $service';
  }

  @override
  String accountRenewBody(String service) {
    return 'Inicia sesión de nuevo para seguir sincronizando lo que ves. Si desconectas, lo que has visto se conserva en $service.';
  }

  @override
  String accountRenewWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count registros de lo que has visto aún no se han enviado. Si desconectas, se perderán.',
      one: 'Un registro de lo que has visto aún no se ha enviado. Si desconectas, se perderá.',
    );
    return '$_temp0';
  }

  @override
  String get accountRenew => 'Iniciar sesión';

  @override
  String get playerTooHeavy =>
      'Este vídeo es demasiado pesado para este dispositivo.';

  @override
  String playerTooHeavyLighter(String options, String tab) {
    return 'Este vídeo es demasiado pesado para este dispositivo. Algo más ligero: $options › $tab';
  }

  @override
  String get playerReasonNotSafe =>
      'la conexión no es segura, comprueba la fecha y la hora de tu dispositivo';

  @override
  String get playerReasonLinkGone => 'el enlace ya no funciona';

  @override
  String get playerPanelSourceSoftware => 'Decodificado por software';

  @override
  String get playerPanelSourceChecked => 'Superó la verificación antibots';

  @override
  String get playerPanelAudioUnread =>
      'No se pudieron leer las pistas de audio';

  @override
  String get playerPanelAudioDelayKept => 'Se recuerda para este título';

  @override
  String get playerPanelTrackForced => 'Forzados';

  @override
  String get playerPanelTrackSdh => 'SDH';

  @override
  String get playerPanelTrackCommentary => 'Comentarios';

  @override
  String get playerPanelSubtitleFailed => 'No se pudo cargar · Reintentar';

  @override
  String get playerPanelSubtitleUnread => 'No se pudieron leer los subtítulos';

  @override
  String get playerPanelSubtitleNoEpisode =>
      'Este episodio no está en el archivo';

  @override
  String get playerPanelSubtitleNoPicker =>
      'Este dispositivo no tiene ninguna app para elegir archivos';

  @override
  String get playerPanelSubtitleSecond => 'Subtítulos secundarios';

  @override
  String get playerSearchAllLanguages => 'Todos los idiomas';

  @override
  String get playerStyleStyled => 'Subtítulos con estilo propio';

  @override
  String get playerStyleAsMade => 'Tal como vienen';

  @override
  String get playerStyleMine => 'Mi estilo';

  @override
  String get playerStatsEngine => 'Motor';

  @override
  String get playerStatsPicture => 'Imagen';

  @override
  String get playerStatsVideo => 'Vídeo';

  @override
  String get playerStatsHardware => 'hardware';

  @override
  String get playerStatsSoftware => 'software';

  @override
  String get playerStatsBuffer => 'Búfer';

  @override
  String get playerStatsDropped => 'Fotogramas perdidos';

  @override
  String get playerStatsRow => 'Estadísticas de reproducción';

  @override
  String get playerStatsRowLine =>
      'Muestra sobre la película el decodificador, la tasa de bits, el búfer y los fotogramas perdidos';

  @override
  String get playerSeekPicturesRow => 'Imágenes en la barra de progreso';

  @override
  String get playerSubtitleLanguageAuto =>
      'El idioma de la app, o inglés si no hay subtítulos en él';

  @override
  String playerStartupTrying(String source) {
    return 'Probando $source';
  }

  @override
  String get playerStartupChecking => 'Comprobando las fuentes…';

  @override
  String get playerStartupHeld => 'Elige una fuente';

  @override
  String get playerStartupChooseFile => 'Elige un archivo';

  @override
  String playerStartupFiles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count archivos',
      one: '$count archivo',
    );
    return '$_temp0';
  }

  @override
  String get playerStartupTryAgain => 'Reintentar';

  @override
  String get playerStartupElsewhere => 'Abrir en otro reproductor';

  @override
  String playerStartupElsewhereIn(String player) {
    return 'Abrir en $player';
  }

  @override
  String playerStartupElsewhereLost(String player, String headers) {
    return '$player no puede enviar $headers, que esta fuente puede necesitar.';
  }

  @override
  String playerStartupElsewhereOver(String player) {
    return '$player empieza desde el principio.';
  }

  @override
  String playerStartupElsewhereMissing(String player) {
    return '$player no está en este dispositivo.';
  }

  @override
  String playerStartupElsewhereFailed(String player) {
    return '$player no abrió el enlace.';
  }

  @override
  String get nuvioSearchForStreams => 'Buscar fuentes';

  @override
  String get stremioSearchAddons => 'Buscar en complementos';

  @override
  String sourcesDebridSending(String service) {
    return 'Enviando el magnet a $service…';
  }

  @override
  String get sourcesDebridReading => 'Leyendo el contenido del torrent…';

  @override
  String sourcesDebridPreparing(String service) {
    return '$service: preparando…';
  }

  @override
  String sourcesDebridFetching(String service, int percent) {
    return '$service: descargando $percent%';
  }

  @override
  String get sourcesDebridUnlocking => 'Desbloqueando el enlace directo…';

  @override
  String get titleForgetFailed =>
      'No se pudo eliminar este título del historial';

  @override
  String get titleStillLoading =>
      'Aún se está cargando. Este tarda más de lo normal.';

  @override
  String get titleOpening => 'Abriendo…';

  @override
  String get titleBookmarked => 'En marcadores';

  @override
  String get titleNameCopied => 'Copiado al portapapeles';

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
    return 'Episodio $number de la temporada $season';
  }

  @override
  String get titleNextEpisode => 'Próximo episodio';

  @override
  String titleAirsIn(String episode) {
    return '$episode se emite en';
  }

  @override
  String get titleAiringNow => 'En emisión ahora';

  @override
  String titleDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days días',
      one: '$days día',
    );
    return '$_temp0';
  }

  @override
  String titleHours(int hours) {
    return '$hours h';
  }

  @override
  String get titleSortAscending => 'Ordenar episodios, ascendente';

  @override
  String get titleSortDescending => 'Ordenar episodios, descendente';

  @override
  String titleSpokenRange(int from, int to) {
    return 'Episodios del $from al $to';
  }

  @override
  String titleChangeRange(String episodes) {
    return '$episodes, cambiar rango';
  }

  @override
  String titlePlaySpecial(String label, int episode) {
    return '$label especial $episode';
  }

  @override
  String titleSpecialNumber(int episode) {
    return 'Especial $episode';
  }

  @override
  String get titleMarkWatched => 'Marcar como visto';

  @override
  String get titleMarkUnwatched => 'Marcar como no visto';

  @override
  String get titleMarkUpTo => 'Marcar este y los anteriores como vistos';

  @override
  String titleMarkedWatched(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString episodios marcados como vistos',
      one: '$countString episodio marcado como visto',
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
      other: '$countString episodios marcados como no vistos',
      one: '$countString episodio marcado como no visto',
    );
    return '$_temp0';
  }

  @override
  String titleUndoMarks(String what) {
    return 'Deshacer: $what';
  }

  @override
  String titleUndoIsAbove(String what) {
    return '$what. El botón Deshacer está encima de los episodios.';
  }

  @override
  String get titleMarksUndone => 'Deshecho';

  @override
  String get titleUndoFailed => 'No se pudo deshacer. Inténtalo de nuevo.';

  @override
  String titleMarkNoSeason(String season) {
    return 'No se pudo cargar $season. No se marcó nada.';
  }

  @override
  String get titleMarksNotSaved => 'No se pudo guardar. No se marcó nada.';

  @override
  String titleLoadingSeason(String season) {
    return 'Cargando $season…';
  }

  @override
  String get titleSelectEpisodes => 'Seleccionar episodios';

  @override
  String get titleSelectThis => 'Seleccionar';

  @override
  String titleSelectedCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString seleccionados',
      one: '$countString seleccionado',
    );
    return '$_temp0';
  }

  @override
  String get titleSelectAll => 'Seleccionar todo';

  @override
  String titleSelectWhole(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Todos ($countString)';
  }

  @override
  String get titleSelectSeasons => 'Todas las temporadas';

  @override
  String get titleStopSelecting => 'Dejar de seleccionar';

  @override
  String get titleUnwatched => 'No visto';

  @override
  String titleSelectNoSeason(String season) {
    return 'No se pudo cargar $season. No se seleccionó nada más.';
  }

  @override
  String get titleFiller => 'Relleno';

  @override
  String get titleRecap => 'Episodio resumen';

  @override
  String get titleSkipFiller => 'Saltar episodios de relleno';

  @override
  String get titleSkipFillerLine => 'Relleno y resúmenes';

  @override
  String get titleCast => 'Reparto';

  @override
  String titleCastVoice(String name) {
    return 'Voz: $name';
  }

  @override
  String get titleTrailers => 'Tráileres y extras';

  @override
  String get titleTrailer => 'Tráiler';

  @override
  String titleTrailerNumber(int number) {
    return 'Tráiler $number';
  }

  @override
  String titleSourcesHaving(int having, int asked) {
    String _temp0 = intl.Intl.pluralLogic(
      asked,
      locale: localeName,
      other: '$asked proveedores',
      one: '$asked proveedor',
    );
    return '$having de $_temp0';
  }

  @override
  String titleSourcesSearched(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Se buscó en $count proveedores',
      one: 'Se buscó en $count proveedor',
    );
    return '$_temp0';
  }

  @override
  String titleSourcesUnanswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count proveedores no respondieron',
      one: '$count proveedor no respondió',
    );
    return '$_temp0';
  }

  @override
  String get titleSourcesSearching => 'Buscando en tus proveedores';

  @override
  String get titleMoreLikeThis => 'Títulos similares';

  @override
  String get nuvioChooseEpisode => 'Elegir un episodio';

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
    return 'Buscar en complementos: T$season E$episode';
  }

  @override
  String stremioAddonCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count complementos',
      one: '$count complemento',
    );
    return '$_temp0';
  }

  @override
  String sourcesCountNotSaved(int count, int others) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count fuentes',
      one: '$count fuente',
    );
    String _temp1 = intl.Intl.pluralLogic(
      others,
      locale: localeName,
      other: '$others no se pueden guardar',
      one: '$others no se puede guardar',
    );
    return '$_temp0, $_temp1';
  }

  @override
  String get titleTorrentsStay =>
      'En este dispositivo, los torrents se reproducen en el reproductor integrado.';

  @override
  String titleTorrentRefused(String player) {
    return 'El sistema no dejó que SkyStream siguiera activo detrás de $player, así que esto se abrió en el reproductor integrado.';
  }

  @override
  String titleTorrentUnclear(String player) {
    return 'Este torrent tiene varios vídeos y $player no puede preguntar cuál, así que se abrió en el reproductor integrado.';
  }

  @override
  String get sourcesByHand => 'Buscar manualmente';

  @override
  String get sourcesByHandHelp =>
      'Escribe un título o un ID de TMDB. Solo se busca de nuevo en los scrapers de Nuvio.';

  @override
  String get sourcesByHandField => 'Título o ID de TMDB';

  @override
  String get sourcesByHandNeedsKey =>
      'Sin una clave de TMDB solo funciona un ID, como tmdb:603.';

  @override
  String get sourcesByHandImdbNeedsKey =>
      'Un ID de IMDb necesita una clave de TMDB. Un ID de TMDB funciona sin ella.';

  @override
  String get sourcesByHandIsFilm =>
      'Esa dirección es de una película, y esto es una serie.';

  @override
  String get sourcesByHandIsSeries =>
      'Esa dirección es de una serie, y esto es una película.';

  @override
  String get sourcesByHandFailed =>
      'No se pudo consultar TMDB. Con un ID funciona de todos modos.';

  @override
  String sourcesByHandId(String id) {
    return 'ID de TMDB $id';
  }

  @override
  String get sourcesByHandReset => 'Restablecer';

  @override
  String sourcesSearchingFor(String title) {
    return 'Buscando: $title';
  }

  @override
  String get titleFindStreams => 'Ir a las fuentes';

  @override
  String get titleDirectLinks => 'Más fuentes';

  @override
  String get titleDirectFromScrapers =>
      'Fuentes encontradas por ID de TMDB, las mejores primero.';

  @override
  String get titleDirectFromAddons =>
      'De tus complementos, las mejores primero.';

  @override
  String get titleDirectFromBoth =>
      'De tus complementos y scrapers, las mejores primero.';

  @override
  String get titleStreamsFromAddons => 'Fuentes de tus complementos activados';

  @override
  String get titleNoAddonHasIt =>
      'Ninguno de tus complementos tiene fuentes para este título.';

  @override
  String get titleNoDirectNotLinked =>
      'Este anime no está vinculado a TMDB, así que no se pueden encontrar más fuentes.';

  @override
  String get titleNoDirectNeedsKey =>
      'La app no tiene clave de TMDB, así que no se pueden encontrar más fuentes.';

  @override
  String get titleNoDirectKeyRefused =>
      'TMDB rechazó la clave, así que no se pueden encontrar más fuentes.';

  @override
  String get titleNoDirectUnreachable =>
      'No se pudo conectar con TMDB, así que no se pueden encontrar más fuentes.';

  @override
  String get titleDetailRelease => 'Estreno';

  @override
  String get titleDetailAwards => 'Premios';

  @override
  String get titleDetailAddon => 'Complemento';

  @override
  String get titleDetailImdbId => 'ID de IMDb';

  @override
  String get titleStatusRumored => 'Rumor';

  @override
  String get titleStatusPlanned => 'En proyecto';

  @override
  String get titleStatusInProduction => 'En producción';

  @override
  String get titleStatusPostProduction => 'Posproducción';

  @override
  String get titleStatusReleased => 'Estrenada';

  @override
  String get titleStatusReturning => 'Habrá más episodios';

  @override
  String get titleStatusEnded => 'Finalizada';

  @override
  String get titleStatusPilot => 'Piloto';

  @override
  String get titleStatusNotReleased => 'Sin estrenar';

  @override
  String get titleStatusOnHiatus => 'En pausa';

  @override
  String titleCreditDirector(String names) {
    return 'Dirección: $names';
  }

  @override
  String titleCreditCreator(String names) {
    return 'Creación: $names';
  }

  @override
  String titleCreditWriter(String names) {
    return 'Guion: $names';
  }

  @override
  String titleNamesAndOthers(String names, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$names y $count más',
    );
    return '$_temp0';
  }

  @override
  String get downloadIsQueued => 'Descarga en cola';

  @override
  String get downloadIsStarting => 'Iniciando descarga';

  @override
  String downloadIsRunning(String percent) {
    return 'Descargando $percent';
  }

  @override
  String get downloadIsPaused => 'Descarga en pausa';

  @override
  String get downloadIsWaiting => 'Descarga en espera';

  @override
  String downloadPercentSpoken(int percent) {
    final intl.NumberFormat percentNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String percentString = percentNumberFormat.format(percent);

    return '$percentString por ciento';
  }

  @override
  String get titleDetailWriter => 'Guion';

  @override
  String get titleProduction => 'Producción';

  @override
  String titleTagline(String tagline) {
    return '“$tagline”';
  }

  @override
  String get titleSelectSource => 'Seleccionar fuente';

  @override
  String get titleDownloadChecking => 'Comprobando…';

  @override
  String get titleDownloadSizeUnknown => 'Tamaño desconocido';

  @override
  String get titleDownloadToUsual => 'Se guardará en tu carpeta Descargas';

  @override
  String titleDownloadToFolder(String folder) {
    return 'Se guardará en $folder';
  }

  @override
  String get titleDownloadToApp =>
      'Se guardará en los archivos propios de SkyStream';

  @override
  String get titleDownloadNone => 'Ninguna de estas fuentes se puede guardar.';

  @override
  String get titleDownloadBegun => 'Descarga iniciada';

  @override
  String titleDownloadMore(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Después, $countString episodios más, cada uno de una fuente como esta',
      one: 'Después, $countString episodio más, de una fuente como esta',
    );
    return '$_temp0';
  }

  @override
  String titleDownloadFirstOf(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Primero de $countString';
  }

  @override
  String titleDownloadsBegun(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Descargando $countString episodios',
      one: 'Descargando $countString episodio',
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
          'Solo se pudieron añadir $countString de $totalString episodios a tus descargas.',
      one:
          'Solo se pudo añadir $countString de $totalString episodios a tus descargas.',
    );
    return '$_temp0';
  }

  @override
  String get titleDownloadOpenSettings => 'Ajustes del sistema';

  @override
  String get titleNoEpisodesNotLinked =>
      'Este anime no está vinculado a TMDB, así que no se pueden mostrar sus episodios.';

  @override
  String get titleNoEpisodesNeedsKey =>
      'La app no tiene clave de TMDB, así que no se pueden mostrar los episodios.';

  @override
  String get titleNoEpisodesKeyRefused =>
      'TMDB rechazó la clave, así que no se pueden mostrar los episodios.';

  @override
  String get titleNoEpisodesUnreachable =>
      'No se pudo conectar con TMDB, así que no se pueden mostrar los episodios.';

  @override
  String get titleCopyOutOfReach =>
      'No se puede acceder a la copia descargada. ¿Está conectada la tarjeta o la unidad?';

  @override
  String get titleSelectEpisode => 'Seleccionar episodio';

  @override
  String get playerReasonLinkNotRenewed =>
      'el enlace ha caducado y no se pudo renovar';

  @override
  String get extFilesMissing => 'Faltan sus archivos';

  @override
  String get extFaultEmpty => 'Introduce una dirección o un código';

  @override
  String get extFaultEmptyAddress => 'Introduce una dirección';

  @override
  String get extFaultBadAddress => 'Eso no es una dirección web ni un código';

  @override
  String get extFaultNoAddress => 'Eso no es una dirección web';

  @override
  String get extFaultUnknownCode =>
      'Ningún repositorio tiene ese código. Comprueba cómo está escrito.';

  @override
  String get extFaultCodeServiceBusy =>
      'El servicio que conoce los códigos está saturado. Inténtalo de nuevo en un minuto o introduce la dirección del repositorio.';

  @override
  String extFaultWebPage(String what) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'Esa dirección muestra una página web. La dirección de un complemento lleva a un archivo, a menudo manifest.json.',
      'other': 'Esa dirección muestra una página web. La dirección de un repositorio lleva a un archivo, que suele acabar en .json.',
    });
    return '$_temp0';
  }

  @override
  String extFaultNotARepository(String what) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'Hay un archivo en esa dirección, pero no es un complemento',
      'other': 'Hay un archivo en esa dirección, pero no es un repositorio',
    });
    return '$_temp0';
  }

  @override
  String get extFaultBroken =>
      'Su archivo está dañado y no se puede leer. Solo quien lo publica puede repararlo.';

  @override
  String get extFaultChangedKind =>
      'Esta dirección contiene ahora otra cosa. Elimínala y vuelve a añadirla.';

  @override
  String get extFollowAgain =>
      'Esta dirección ahora tiene un solo repositorio, no una lista. Deja de seguirla y vuelve a añadirla.';

  @override
  String get extFaultEmptyList => 'No ofrece nada que instalar';

  @override
  String extFaultTooMany(String count) {
    return 'La lista es más larga de lo que esta app puede leer ($count como máximo)';
  }

  @override
  String extFaultNoHost(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': 'No se encontró $host. Comprueba tu conexión y la dirección.',
      'other':
          'No se encontró esa dirección. Compruébala, y también tu conexión.',
    });
    return '$_temp0';
  }

  @override
  String extFaultNoConnection(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes':
          'No se pudo conectar con $host. Comprueba tu conexión o inténtalo más tarde.',
      'other':
          'No se pudo conectar. Comprueba tu conexión o inténtalo más tarde.',
    });
    return '$_temp0';
  }

  @override
  String extFaultTimeout(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host tarda demasiado en responder. Inténtalo más tarde.',
      'other': 'Tarda demasiado en responder. Inténtalo más tarde.',
    });
    return '$_temp0';
  }

  @override
  String extFaultInsecure(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes':
          'La conexión con $host no es segura. Comprueba la fecha y la hora de tu dispositivo.',
      'other': 'La conexión no es segura. Comprueba la fecha y la hora de tu dispositivo.',
    });
    return '$_temp0';
  }

  @override
  String extFaultGithubProxy(String reason) {
    return '$reason Si GitHub está bloqueado donde estás, activa Proxy de GitHub.';
  }

  @override
  String get extFaultNotFound => 'No hay nada en esa dirección';

  @override
  String extFaultRefused(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host se niega a responder a esta app',
      'other': 'Se niega a responder a esta app',
    });
    return '$_temp0';
  }

  @override
  String extFaultRateLimited(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host pide una pausa. Inténtalo de nuevo en unos minutos.',
      'other':
          'El servidor pide una pausa. Inténtalo de nuevo en unos minutos.',
    });
    return '$_temp0';
  }

  @override
  String extFaultServerError(String known, String host, String number) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes':
          '$host tiene un problema ahora mismo (error $number). Inténtalo más tarde.',
      'other':
          'Su servidor tiene un problema ahora mismo (error $number). Inténtalo más tarde.',
    });
    return '$_temp0';
  }

  @override
  String extFaultTooLarge(String size) {
    return 'Es demasiado grande para cargarlo ($size como máximo)';
  }

  @override
  String get extFaultNoRoom =>
      'Tus repositorios ocupan demasiado en conjunto. Elimina uno antes.';

  @override
  String get extFaultBadDownload => 'La descarga está dañada';

  @override
  String get extFaultWrongPlugin =>
      'Lo descargado es otra extensión, no la que estaba en la lista, así que no se instaló';

  @override
  String get extFaultNameClash =>
      'Una extensión instalada usa el mismo nombre de carpeta';

  @override
  String get extFaultReservedName =>
      'Su nombre está reservado para esta app, así que no se puede instalar';

  @override
  String get extFaultNoSpace => 'No queda espacio en este dispositivo';

  @override
  String get extFaultMemory =>
      'Necesita más memoria RAM de la que este dispositivo puede darle';

  @override
  String get extFaultHung =>
      'Dejó de responder dos veces. Tendrá otra oportunidad cuando la app se inicie de nuevo.';

  @override
  String get extFaultLoadFailed => 'No se puede cargar';

  @override
  String extFaultLoadFailedWhy(String words) {
    return 'No se puede cargar: $words';
  }

  @override
  String get playerPipRowOn =>
      'El vídeo también sigue en una ventana pequeña cuando sales de la app';

  @override
  String get playerPictureInPicture => 'Imagen en imagen';

  @override
  String get playerInPictureInPicture =>
      'Reproduciendo en modo imagen en imagen';

  @override
  String get playerBringPictureBack => 'Volver a verlo aquí';

  @override
  String playerSpokenLeft(String time, String length) {
    return 'Restante: $time de $length';
  }

  @override
  String get playerShowTimeLeft => 'Mostrar el tiempo restante';

  @override
  String get playerShowTimePlayed => 'Mostrar el tiempo transcurrido';

  @override
  String get playerAutoplayNextTitle => 'Reproducir el siguiente episodio';

  @override
  String get playerAutoplayNextOn =>
      'El siguiente episodio empieza automáticamente cuando termina uno';

  @override
  String get playerAutoplayNextOff =>
      'El siguiente episodio se ofrece, pero no empieza automáticamente';

  @override
  String get settingsSkipFillerLine =>
      'Se salta el relleno y los resúmenes del anime';

  @override
  String get playerBufferLength => 'Duración del búfer';

  @override
  String playerBufferLengthUpTo(int minutes) {
    return 'Hasta $minutes min';
  }

  @override
  String get playerBufferLengthNote =>
      'Un búfer más largo aguanta mejor una conexión que va y viene. El límite es la memoria RAM: cuanto mejor es la imagen, menos minutos caben.';

  @override
  String playerBufferLengthUpToHls(int minutes) {
    return 'Hasta $minutes min, vídeos HLS hasta 2 min';
  }

  @override
  String get playerDecoder => 'Decodificador';

  @override
  String get playerDecoderAutoLine => 'Lo que convenga a este dispositivo';

  @override
  String get playerDecoderDeviceFirst => 'Primero el dispositivo';

  @override
  String get playerDecoderDeviceFirstLine =>
      'La app decodifica lo que el dispositivo no puede';

  @override
  String get playerDecoderAppFirst => 'Primero la app';

  @override
  String get playerDecoderAppFirstLine =>
      'Pruébalo cuando la imagen se vea mal. Consume más energía';

  @override
  String get playerDecoderDeviceOnly => 'Solo el dispositivo';

  @override
  String get playerDecoderDeviceOnlyLine =>
      'Lo que el dispositivo no puede decodificar no se reproduce';

  @override
  String get playerDecoderAppSound =>
      'Imagen con el dispositivo, sonido con la app';

  @override
  String get playerDecoderAppSoundLine =>
      'Pruébalo cuando falte el sonido o se corte';

  @override
  String get playerDecoderDeviceSound =>
      'Imagen con el dispositivo, sonido primero con el dispositivo';

  @override
  String get playerDecoderDeviceSoundLine =>
      'La app decodifica solo el sonido que el dispositivo no puede';

  @override
  String get playerDecoderSwitchOn =>
      'La tarjeta gráfica decodifica los vídeos, lo que ahorra energía';

  @override
  String get playerDecoderSwitchOff =>
      'El procesador decodifica los vídeos. Puede ayudar cuando la imagen se ve mal';

  @override
  String get playerNightMode => 'Modo nocturno';

  @override
  String get playerNightModeLine =>
      'Sube las voces bajas y baja el sonido de las escenas ruidosas';

  @override
  String get playerNightModeNotHls =>
      'Sube las voces bajas y baja el sonido de las escenas ruidosas, pero no en vídeos HLS';

  @override
  String get playerPassthrough => 'Paso directo de audio';

  @override
  String get playerPassthroughAutoLine =>
      'La TV o el receptor recibe el sonido original, como Dolby, si puede reproducirlo';

  @override
  String get playerPassthroughOffLine =>
      'Este dispositivo decodifica el sonido. Pruébalo cuando no oigas nada';

  @override
  String get playerPassthroughNightMode =>
      'No se usa mientras el modo nocturno está activado';

  @override
  String get playerPassthroughAppSound =>
      'No se usa mientras la app decodifica el sonido';

  @override
  String get playerAdvanced => 'Avanzado';

  @override
  String get playerToneMapping => 'Mapeo de tonos';

  @override
  String get playerToneMappingNote =>
      'Cómo se ve un vídeo HDR en una pantalla sin HDR. Prueba otro cuando las películas se vean demasiado oscuras o pálidas.';

  @override
  String get playerDeinterlace => 'Desentrelazado';

  @override
  String get playerDeinterlaceNote =>
      'Hace desaparecer las líneas finas que se ven en las grabaciones de TV cuando algo se mueve.';

  @override
  String get playerBackgroundAudio => 'Seguir reproduciendo en segundo plano';

  @override
  String get playerBackgroundAudioLine =>
      'Oyes el vídeo aunque abras otra app o apagues la pantalla';

  @override
  String get settingsCrashNotice => 'SkyStream se cerró inesperadamente.';

  @override
  String settingsCrashNoticeWay(String settings, String section, String page) {
    return 'Guardar informe: $settings › $section › $page.';
  }

  @override
  String get settingsCrashNoticeShare => 'Compartir informe';

  @override
  String get settingsCrashNoticeSave => 'Guardar informe…';

  @override
  String get settingsResetAlso =>
      'Se conservan las descargas y tus credenciales de los servicios de seguimiento y debrid. Las cuentas de subtítulos y tus propias claves API se quitan de la app.';

  @override
  String get settingsResetConfirm => 'Restablecer';

  @override
  String get settingsResetClearing => 'Borrando…';

  @override
  String get settingsResetDone =>
      'Se borraron los ajustes, los marcadores y el historial.';

  @override
  String get settingsResetRefused =>
      'No se pudo restablecer. No se cambió nada.';

  @override
  String get settingsResetNeedsRoom =>
      'Puede que haga falta algo de espacio libre.';

  @override
  String get settingsResetPartly => 'No se pudo borrar todo.';

  @override
  String get settingsResetAgain =>
      'Reinicia SkyStream e inténtalo de nuevo. Puede que haga falta algo de espacio libre.';

  @override
  String get settingsFactoryStays =>
      'Las descargas terminadas se quedan en este dispositivo, pero SkyStream ya no las mostrará. SkyStream se cierra al terminar. Vuelve a abrir la app para empezar de cero.';

  @override
  String get settingsFactorySure => 'Entiendo que esto no se puede deshacer';

  @override
  String get settingsFactoryStopped =>
      'El restablecimiento se detuvo. Puede que las descargas sin terminar se hayan perdido; todo lo demás sigue como estaba. Libera espacio e inténtalo de nuevo.';

  @override
  String get settingsFactoryDownloads =>
      'No se pudieron eliminar las descargas sin terminar.';

  @override
  String get settingsFactoryDownloadsOff =>
      'Las descargas volverán a funcionar cuando reinicies SkyStream.';

  @override
  String get settingsFactorySignIns =>
      'No se pudieron eliminar tus credenciales: el almacén de contraseñas del sistema está bloqueado o no responde.';

  @override
  String get settingsFactoryRest => 'Eliminar el resto';

  @override
  String get settingsFactoryRefused =>
      'Android no dejó que SkyStream eliminara sus datos. Puedes hacerlo en la página de la app en los ajustes de Android: Almacenamiento y luego Borrar datos.';

  @override
  String get settingsFactoryOpenSettings => 'Ajustes de Android';

  @override
  String get settingsFactoryDone =>
      'Listo. Vuelve a abrir SkyStream para empezar de cero.';

  @override
  String get settingsFactoryUnfinished =>
      'SkyStream aún no pudo eliminarlo todo. Puede que otra app tenga un archivo abierto.';

  @override
  String get settingsResetOnly => 'Restablecer ajustes';

  @override
  String get settingsResetOnlyLine =>
      'Tus ajustes vuelven a sus valores predeterminados y se eliminan las credenciales guardadas con ellos. Todo lo demás se conserva.';

  @override
  String get settingsSearch => 'Buscar en ajustes';

  @override
  String get settingsLogs => 'Registros';

  @override
  String get settingsLogsNote =>
      'Lo que la app ha hecho últimamente, con lo más reciente primero. El informe también lo incluye, junto con los últimos cierres inesperados y qué dispositivo es. Puede contener títulos, sitios y nombres de carpetas; las contraseñas y las claves se quitan.';

  @override
  String get settingsLogsEmpty => 'Aún no hay nada en el registro.';

  @override
  String get settingsReportSaveAs => 'Guardar…';

  @override
  String get settingsReportSave => 'Guardar informe';

  @override
  String get settingsReportSaveLine =>
      'Como archivo de texto en Download/Skystream';

  @override
  String settingsReportSaved(String file) {
    return 'Guardado como $file';
  }

  @override
  String get settingsReportFailed => 'No se pudo escribir el informe.';

  @override
  String get settingsReportNotAllowed =>
      'SkyStream no puede escribir archivos aquí. Permítelo en los ajustes del dispositivo.';

  @override
  String settingsLicenceCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count licencias',
      one: '$count licencia',
    );
    return '$_temp0';
  }

  @override
  String get settingsPoweredByFlutter => 'Hecho con Flutter';

  @override
  String get settingsLicencesUnread => 'No se pudieron leer las licencias.';

  @override
  String get settingsStorage => 'Almacenamiento y restablecimiento';

  @override
  String get settingsCacheNotCleared =>
      'Una parte de la caché no se pudo limpiar.';

  @override
  String updateYouHave(String version) {
    return 'Tienes la $version';
  }

  @override
  String get updateWhatsNew => 'Novedades';

  @override
  String get updateHide => 'Ocultar';

  @override
  String get updateHideLine => 'Atrás oculta esto. La descarga continúa.';

  @override
  String updateReady(String version) {
    return 'SkyStream $version está listo para instalar.';
  }

  @override
  String updateReadyWay(String settings, String about) {
    return 'Instálalo desde $settings › $about.';
  }

  @override
  String get updateNotAllowed =>
      'SkyStream aún no tiene permiso para instalar apps. Permítelo e inténtalo de nuevo.';

  @override
  String get updateNotOpened =>
      'El instalador no se abrió. Inténtalo de nuevo.';

  @override
  String get updateGone =>
      'El archivo descargado ya no está. Descárgalo de nuevo.';

  @override
  String get updateStopped => 'La descarga se detuvo. Inténtalo de nuevo.';

  @override
  String get updateNoNetwork =>
      'No se pudo descargar la actualización: sin conexión.';

  @override
  String get updateDamaged => 'El archivo llegó dañado. Inténtalo de nuevo.';

  @override
  String updateNoRoom(String size) {
    return 'No hay espacio suficiente: la actualización necesita $size.';
  }

  @override
  String get updateNoFile =>
      'Esta versión no tiene ningún archivo para tu dispositivo.';

  @override
  String get updateOpenPage => 'Abrir la página';

  @override
  String updateUpToDate(String when) {
    return 'Al día · comprobado: $when';
  }

  @override
  String updateIsAvailable(String version) {
    return 'SkyStream $version está disponible';
  }

  @override
  String updateComing(String percent) {
    return 'Descargando · $percent';
  }

  @override
  String get updateReadyLine => 'Lista para instalar';

  @override
  String get updateChecking => 'Comprobando…';

  @override
  String get updateNeverChecked => 'Sin comprobar todavía';

  @override
  String get updateCheckNoNetwork => 'No se pudo comprobar: sin conexión';

  @override
  String get updateCheckNoAnswer => 'No se pudo comprobar: GitHub no respondió';

  @override
  String get updateCheckTooMany =>
      'No se pudo comprobar: demasiadas solicitudes. Inténtalo más tarde.';

  @override
  String get updateCheckUnread =>
      'No se pudo comprobar: la respuesta de GitHub no se pudo leer';

  @override
  String get providersAllOff => 'Tus proveedores están desactivados';

  @override
  String get providersAllOffBody => 'Activa uno en Extensiones.';

  @override
  String get playerKeepRunningChannel => 'Torrents en otro reproductor';

  @override
  String get playerKeepRunningTitle => 'SkyStream sigue activo';

  @override
  String get playerKeepRunningText =>
      'El otro reproductor recibe el vídeo desde aquí. Detener lo corta también allí.';

  @override
  String get playerKeepRunningStop => 'Detener';

  @override
  String extFaultOtherSystem(String what, String system, String page) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'Este es un complemento de $system. Añádelo en $page.',
      'other': 'Este es un repositorio de $system. Añádelo en $page.',
    });
    return '$_temp0';
  }

  @override
  String get extHubChecking => 'Comprobando…';

  @override
  String extHubCheckingOf(int done, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: 'Comprobando $done de $total repositorios…',
      one: 'Comprobando $total repositorio…',
    );
    return '$_temp0';
  }

  @override
  String extHubUpdating(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Actualizando $count proveedores…',
      one: 'Actualizando $count proveedor…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOffline => 'Sin conexión · lo instalado funciona';

  @override
  String extHubAttention(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count requieren atención',
      one: '$count requiere atención',
    );
    return '$_temp0';
  }

  @override
  String extHubNotCheckedOne(String name) {
    return 'No se pudo comprobar $name';
  }

  @override
  String extHubNotCheckedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'No se pudieron comprobar $count repositorios',
      one: 'No se pudo comprobar $count repositorio',
    );
    return '$_temp0';
  }

  @override
  String extHubUpdated(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count actualizaciones hechas',
      one: '$count actualización hecha',
    );
    return '$_temp0';
  }

  @override
  String get extHubUpToDate => 'Al día';

  @override
  String get extHubAutomatic => 'Actualización automática';

  @override
  String get extNotChecked => 'Sin comprobar todavía';

  @override
  String extChecked(String when) {
    return 'comprobado $when';
  }

  @override
  String get extAgoNow => 'ahora mismo';

  @override
  String extAgoMinutes(int count) {
    return 'hace $count min';
  }

  @override
  String extAgoHours(int count) {
    return 'hace $count h';
  }

  @override
  String extAgoDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'hace $count días',
      one: 'hace $count día',
    );
    return '$_temp0';
  }

  @override
  String get extRowInstalling => 'Instalando…';

  @override
  String extRowUpdatingTo(String version) {
    return 'Actualizando a $version…';
  }

  @override
  String get extRowUpdating => 'Actualizando…';

  @override
  String get extRowRemoving => 'Eliminando…';

  @override
  String get extRowLoading => 'Cargando…';

  @override
  String get extRowInstallFailed => 'No se pudo instalar';

  @override
  String extRowUpdateFailedTo(String version) {
    return 'No se pudo actualizar a $version';
  }

  @override
  String get extRowUpdateFailed => 'No se pudo actualizar';

  @override
  String get extRowRemoveFailed => 'No se pudo eliminar';

  @override
  String extRowUpdatedTo(String version) {
    return 'Actualizado a $version';
  }

  @override
  String get extRowUpdated => 'Actualizado';

  @override
  String get extRowRemoved => 'Eliminado';

  @override
  String extRowNewer(String version) {
    return 'La versión $version está disponible';
  }

  @override
  String extCheckRunning(String host) {
    return 'Verificación en $host…';
  }

  @override
  String extCheckUnreachable(String host) {
    return 'No se pudo acceder a $host';
  }

  @override
  String extCheckBlocked(String host) {
    return '$host bloquea esta app';
  }

  @override
  String extCheckElsewhere(String host) {
    return '$host lleva a otro sitio';
  }

  @override
  String extCheckNotCleared(String host) {
    return '$host sigue pidiendo su verificación';
  }

  @override
  String get extCheckOutdated =>
      'Necesita un Android System WebView más reciente';

  @override
  String extCheckRefused(String host) {
    return '$host sigue rechazando esta app';
  }

  @override
  String extCheckKeepsAsking(String host) {
    return '$host pide la verificación una y otra vez';
  }

  @override
  String get extInstallCopy => 'Instalar esta copia';

  @override
  String extInstallNamed(String name) {
    return 'Instalar $name';
  }

  @override
  String extInstallCopyNamed(String name) {
    return 'Instalar esta copia de $name';
  }

  @override
  String get extNotInAnyRepository => 'En ningún repositorio';

  @override
  String get extBadgeDown => 'Caído';

  @override
  String get extBadgeSlow => 'Lento';

  @override
  String get extBadgeBeta => 'Beta';

  @override
  String get extBadgeNew => 'Nuevo';

  @override
  String extCountProviders(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString proveedores',
      one: '$countString proveedor',
    );
    return '$_temp0';
  }

  @override
  String extCountInstalled(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString en la app';
  }

  @override
  String extCountNew(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString novedades',
      one: '$countString novedad',
    );
    return '$_temp0';
  }

  @override
  String get extRepoEmpty => 'No ofrece nada';

  @override
  String get extRepoFailed => 'No se pudo cargar';

  @override
  String extRepoFrom(String name) {
    return 'De $name';
  }

  @override
  String extCollectionFollows(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Siguiendo $countString repositorios',
      one: 'Siguiendo $countString repositorio',
    );
    return '$_temp0';
  }

  @override
  String get extSectionListed => 'En los repositorios';

  @override
  String extSearchHint(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Buscar en $countString proveedores',
      one: 'Buscar en $countString proveedor',
      zero: 'Buscar proveedores',
    );
    return '$_temp0';
  }

  @override
  String extNoMatch(String query) {
    return 'Ningún proveedor coincide con “$query”';
  }

  @override
  String get extNothingInstalled =>
      'Aún no hay nada instalado. Abre uno de los repositorios de abajo para instalar proveedores.';

  @override
  String get extFirstRunTitle => 'Añade un repositorio para tener proveedores';

  @override
  String get extFirstRunBody =>
      'Los repositorios ofrecen los proveedores que puedes instalar. Pega una dirección o escribe un código.';

  @override
  String get extAddRepository => 'Añadir repositorio';

  @override
  String get refreshRepository => 'Recargar';

  @override
  String extensionSystemOff(String system) {
    return '$system está desactivado';
  }

  @override
  String extFormSubtitle(String version) {
    return 'Ajustes · versión $version';
  }

  @override
  String get extFormProviders => 'Proveedores';

  @override
  String get extFormNoneOn => 'Ninguno de sus proveedores está activado';

  @override
  String get extFormAddress => 'Dirección del sitio web';

  @override
  String get extFormAddressOwn => 'La propia de la extensión';

  @override
  String get extFormAddressOther => 'Otra dirección…';

  @override
  String get extFormNothing => 'Aquí no hay nada que ajustar.';

  @override
  String get extFormSwitchOn =>
      'Activa la extensión para ver todos sus ajustes.';

  @override
  String get extFormNotRunning => 'La extensión no está en marcha ahora mismo';

  @override
  String get extFormReading => 'Leyendo sus ajustes…';

  @override
  String extFormMissing(String reason) {
    return 'Puede que falten algunos de sus ajustes: $reason';
  }

  @override
  String get extFormDiscardTitle => '¿Descartar los cambios?';

  @override
  String get extFormDiscard => 'Descartar';

  @override
  String get extFormKeepEditing => 'Seguir editando';

  @override
  String get extFormNotSaved =>
      'No se pudo guardar. Tus cambios siguen aquí. Inténtalo de nuevo.';

  @override
  String get extFormNoRoom =>
      'No se pudo guardar: no queda espacio en este dispositivo. Tus cambios siguen aquí. Libera espacio y guarda de nuevo.';

  @override
  String get extFormSaved => 'Ajustes guardados';

  @override
  String extFormProvidersOff(int off, int all) {
    String _temp0 = intl.Intl.pluralLogic(
      off,
      locale: localeName,
      other: '$off de $all proveedores están desactivados',
      one: '$off de $all proveedores está desactivado',
    );
    return '$_temp0';
  }

  @override
  String extSwapUnknown(String version, String repoName) {
    return 'Se instalará la versión $version de $repoName en lugar de la copia que tienes, y a partir de entonces sus actualizaciones vendrán solo de $repoName.';
  }

  @override
  String extSwapKeeps(String repoName) {
    return 'Lo que configuraste en esta extensión, también las contraseñas, se queda con la copia que tienes ahora y vuelve si regresas a ella. La copia nueva empieza de cero. Instálala solo si confías en $repoName.';
  }

  @override
  String playerGoOnFrom(String time) {
    return 'Seguir desde $time';
  }

  @override
  String playerGoOnFromOtherDevice(String time) {
    return 'Seguir desde $time, donde lo dejaste en otro dispositivo';
  }

  @override
  String extInstallFrom(String name) {
    return 'Instalar desde $name';
  }

  @override
  String get extDetailUpdatesFrom => 'Se actualiza desde';

  @override
  String get extDetailAlsoIn => 'También en';

  @override
  String extDetailVersionNewer(String version, String newer) {
    return '$version ($newer disponible)';
  }

  @override
  String get extDetailAuthors => 'Autores';

  @override
  String get extDetailLanguages => 'Idiomas';

  @override
  String get extDetailTypes => 'Tipos';

  @override
  String get extDetailSize => 'Tamaño';

  @override
  String get extDetailPackage => 'ID del paquete';

  @override
  String get extDetailUnlisted =>
      'Sigue funcionando, pero ya no recibe actualizaciones';

  @override
  String extDetailUndo(String name) {
    return 'Vuelve a instalar desde $name para deshacerlo';
  }

  @override
  String extRemoveBody(String name) {
    return 'Los marcadores de $name se conservan. Lo que configuraste en esta extensión, también las contraseñas, se conserva en este dispositivo hasta que lo elimines.';
  }

  @override
  String get extForget => 'Eliminar sus ajustes';

  @override
  String extForgetTitle(String name) {
    return '¿Eliminar los ajustes de $name?';
  }

  @override
  String get extForgetBody =>
      'Se elimina todo lo que esta extensión guardó en este dispositivo, también las contraseñas. Si se instala de nuevo, empezará de cero.';

  @override
  String extForgotten(String name) {
    return 'Se eliminaron los ajustes de $name';
  }

  @override
  String extToastInstalled(String name) {
    return 'Se instaló $name';
  }

  @override
  String extToastUpdated(String name) {
    return 'Se actualizó $name';
  }

  @override
  String extToastInstallFailed(String name) {
    return 'No se pudo instalar $name';
  }

  @override
  String extToastUpdateFailed(String name) {
    return 'No se pudo actualizar $name';
  }

  @override
  String extToastRemoveFailed(String name) {
    return 'No se pudo eliminar $name';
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
          'Se eliminan el repositorio y los $countString proveedores instalados desde él.',
      one:
          'Se eliminan el repositorio y $countString proveedor instalado desde él.',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveRepoOnly => 'Se elimina el repositorio.';

  @override
  String get extRemoveRepoNothing => 'No hay nada instalado desde él.';

  @override
  String extRemoveRepoMoves(int count, String name) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$countString proveedores se conservan y reciben sus actualizaciones de $name.',
      one:
          '$countString proveedor se conserva y recibe sus actualizaciones de $name.',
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
          '$countString proveedores se conservan, pero ya no reciben actualizaciones.',
      one:
          '$countString proveedor se conserva, pero ya no recibe actualizaciones.',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveRepoSettings =>
      'Sus ajustes, también las contraseñas, se conservan en este dispositivo.';

  @override
  String extRemoveRepoUnfollows(String name) {
    return 'Se deja de seguir $name.';
  }

  @override
  String get extRemoveRepoChanged => 'Algo ha cambiado mientras tanto.';

  @override
  String extSwapRemoved(String version, String repoName) {
    return 'Se instalará la versión $version de $repoName, y a partir de entonces sus actualizaciones vendrán solo de $repoName.';
  }

  @override
  String extSwapLeft(String repoName) {
    return 'Lo que dejó en este dispositivo la copia eliminada, también las contraseñas, sigue siendo solo suyo, y la copia nueva no puede leerlo. Instálala solo si confías en $repoName.';
  }

  @override
  String get debrid => 'Debrid';

  @override
  String get debridAbout =>
      'Reproduce torrents a través de tu servicio debrid, como enlaces directos.';

  @override
  String get debridNotPremium => 'No es una cuenta premium';

  @override
  String debridCodeRefused(String service) {
    return '$service ya no acepta el código';
  }

  @override
  String get debridCodeUnread => 'Ahora no se puede leer el código guardado';

  @override
  String get debridStoreUnread =>
      'Ahora no se puede leer el almacenamiento protegido';

  @override
  String get debridService => 'Servicio';

  @override
  String get debridCode => 'Código';

  @override
  String get debridShowCode => 'Mostrar código';

  @override
  String debridCodeFrom(String page) {
    return 'Cópialo de $page.';
  }

  @override
  String debridCodeNeeded(String service) {
    return 'Introduce tu código de $service.';
  }

  @override
  String debridCodeNeededUnread(String service) {
    return 'Introduce tu código de $service. Si hay uno guardado, ahora no se puede leer.';
  }

  @override
  String get debridCodeSaved => 'Hay un código guardado.';

  @override
  String get debridReplace => 'Cambiar';

  @override
  String debridCodeWrong(String service) {
    return '$service dice que este código no es correcto. Cópialo de nuevo desde la página de tu cuenta.';
  }

  @override
  String debridNoAnswer(String service) {
    return '$service no respondió a tiempo.';
  }

  @override
  String get debridOffline => 'Parece que no tienes conexión.';

  @override
  String debridTrouble(String service) {
    return '$service tiene problemas ahora mismo.';
  }

  @override
  String debridTooMany(String service) {
    return '$service recibió demasiadas solicitudes. Espera un minuto.';
  }

  @override
  String debridBlocked(String service) {
    return '$service rechaza esta red. Puede deberse a una VPN o a tu proveedor de Internet.';
  }

  @override
  String debridLocked(String service) {
    return '$service ha bloqueado esta cuenta.';
  }

  @override
  String debridSays(String service, String message) {
    return '$service dice: $message';
  }

  @override
  String debridAnswerUnread(String service) {
    return '$service dio una respuesta que SkyStream no puede leer. Inténtalo más tarde.';
  }

  @override
  String get debridNotSaved =>
      'No se pudo guardar el código. ¿Está lleno el disco?';

  @override
  String get debridNotDeleted =>
      'No se pudo eliminar el código. ¿Está lleno el disco?';

  @override
  String get debridCodeUnreadNote =>
      'Ahora no se puede leer el código guardado. Hasta que se pueda, debrid está desactivado.';

  @override
  String get debridStoreUnreadNote =>
      'Ahora no se puede leer el almacenamiento protegido. Si hay un código guardado en él, no funcionará hasta que se pueda.';

  @override
  String get debridDisconnectBody =>
      'Se elimina el código guardado. Para conectar de nuevo, tendrás que volver a introducirlo.';

  @override
  String get libraryReasonDebridSignIn => 'Inicia sesión en tu servicio debrid';

  @override
  String get libraryReasonDebridAccount =>
      'Tu cuenta debrid no admite más por ahora';

  @override
  String get libraryReasonDebridFetch => 'Tu servicio debrid no pudo obtenerlo';

  @override
  String get libraryDebridFetches => 'Tu servicio debrid lo está obteniendo';

  @override
  String get libraryNoticeOpen => 'Abre SkyStream para continuar.';

  @override
  String libraryNoticeCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString descargas',
      one: '$countString descarga',
    );
    return '$_temp0';
  }

  @override
  String libraryNoticeFinishedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count descargas terminadas',
      one: '$count descarga terminada',
    );
    return '$_temp0';
  }

  @override
  String libraryNoticeStoppedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count descargas detenidas',
      one: '$count descarga detenida',
    );
    return '$_temp0';
  }

  @override
  String get libraryNoticeNoMemory =>
      'Esperando a que este dispositivo tenga más memoria RAM libre';

  @override
  String extInstallAll(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Instalar todo ($countString)';
  }

  @override
  String get extAllInstalled => 'Todo instalado';

  @override
  String get extStop => 'Detener';

  @override
  String extInstallingOf(int at, int total) {
    final intl.NumberFormat atNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String atString = atNumberFormat.format(at);
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return 'Instalando $atString de $totalString…';
  }

  @override
  String extCountFailed(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString con error';
  }

  @override
  String get extInstallStopped => 'Detenido';

  @override
  String extCountElsewhere(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString vienen de otro repositorio',
      one: '$countString viene de otro repositorio',
    );
    return '$_temp0';
  }

  @override
  String extInstalledFrom(String name) {
    return 'Instalado desde $name';
  }

  @override
  String get extStopFollowing => 'Dejar de seguir';

  @override
  String extStopFollowingAsk(String name) {
    return '¿Dejar de seguir $name?';
  }

  @override
  String get extStopFollowingBody =>
      'Los repositorios que trajo se conservan, con sus extensiones. Los nuevos que incluya ya no se añadirán.';

  @override
  String get extCollectionBrought => 'Trajo estos repositorios';

  @override
  String extCollectionMissing(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'La colección incluye $count más que no están aquí.',
      one: 'La colección incluye $count más que no está aquí.',
    );
    return '$_temp0';
  }

  @override
  String get extCollectionBroughtNone =>
      'Ninguno de sus repositorios está aquí.';

  @override
  String get extAddHelp => 'Pega una dirección o escribe un código.';

  @override
  String get extAddField => 'Dirección o código del repositorio';

  @override
  String get extAddPaste => 'Pegar';

  @override
  String get extAddNothingToPaste => 'No hay texto que pegar';

  @override
  String get extAddAdd => 'Añadir';

  @override
  String get extAddAdding => 'Añadiendo…';

  @override
  String extAddReading(int done, int total) {
    return '$done de $total repositorios…';
  }

  @override
  String extAddOpenPage(String page) {
    return 'Abrir $page';
  }

  @override
  String extAddAdded(String name, String what) {
    return 'Se añadió $name · $what';
  }

  @override
  String extAddAddedNamed(String name) {
    return 'Se añadió $name';
  }

  @override
  String extAddFollowed(int count, String name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Se añadieron $count repositorios de $name',
      one: 'Se añadió $count repositorio de $name',
    );
    return '$_temp0';
  }

  @override
  String extAddFollowedSome(int count, int total, String name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Se añadieron $count de $total repositorios de $name',
      one: 'Se añadió $count de $total repositorios de $name',
    );
    return '$_temp0';
  }

  @override
  String extAddAlready(String name) {
    return 'Ya estaba añadido · $name';
  }

  @override
  String get extSettingsNeedsAttention => 'Ajustes, requiere atención';

  @override
  String extNewsUpdatedOne(String name) {
    return 'Se actualizó $name';
  }

  @override
  String extNewsUpdatedTwo(String first, String second) {
    return 'Se actualizaron $first y $second';
  }

  @override
  String extNewsUpdated(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count proveedores actualizados',
      one: '$count proveedor actualizado',
    );
    return '$_temp0';
  }

  @override
  String extNewsFreshOne(String name) {
    return 'Proveedor nuevo: $name';
  }

  @override
  String extNewsFreshTwo(String first, String second) {
    return 'Proveedores nuevos: $first y $second';
  }

  @override
  String extNewsFresh(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count proveedores nuevos',
      one: '$count proveedor nuevo',
    );
    return '$_temp0';
  }

  @override
  String extNewsUpdatedExtensions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count extensiones actualizadas',
      one: '$count extensión actualizada',
    );
    return '$_temp0';
  }

  @override
  String extNewsFreshOneExtension(String name) {
    return 'Extensión nueva: $name';
  }

  @override
  String extNewsFreshTwoExtensions(String first, String second) {
    return 'Extensiones nuevas: $first y $second';
  }

  @override
  String extNewsFreshExtensions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count extensiones nuevas',
      one: '$count extensión nueva',
    );
    return '$_temp0';
  }

  @override
  String extSwapMayKeep(String repoName) {
    return 'No se sabe de qué repositorio son los ajustes de esta extensión, así que la copia nueva podría leerlos, también las contraseñas. Instálala solo si confías en $repoName.';
  }

  @override
  String extSwapGets(String repoName) {
    return 'Lo que configuraste en esta extensión, también las contraseñas, era para la copia de $repoName, así que lo recibe la copia nueva. Instálala solo si confías en $repoName.';
  }

  @override
  String extSwapKeepsFor(String source, String repoName) {
    return 'Lo que configuraste en esta extensión, también las contraseñas, se guarda para la copia de $source. La copia nueva no puede leerlo. Instálala solo si confías en $repoName.';
  }

  @override
  String extSwapGoesBack(String repoName) {
    return 'Lo que configuraste en esta extensión, también las contraseñas, se queda con la copia que tienes ahora. La copia nueva recupera lo que configuraste cuando era de $repoName. Instálala solo si confías en $repoName.';
  }

  @override
  String extKeptFrom(String source) {
    return 'Se conservan los ajustes de la copia de $source. Esta copia no puede leerlos.';
  }

  @override
  String get extKeptOld =>
      'Se conservan ajustes anteriores, pero no se sabe de qué repositorio son. Esta copia no puede leerlos.';

  @override
  String get extKeptUse => 'Usarlos aquí';

  @override
  String extKeptUseFrom(String source) {
    return 'Usar ajustes de $source';
  }

  @override
  String get extKeptUseOld => 'Usar ajustes anteriores';

  @override
  String extKeptTitle(String name) {
    return '¿Usar aquí estos ajustes de $name?';
  }

  @override
  String extKeptBody(String name, String source, String repoName) {
    return 'Esta copia de $name podrá leer entonces lo que configuraste para $source, también las contraseñas, y se perderá lo que configuraste en esta copia. Hazlo solo si confías en $repoName.';
  }

  @override
  String extKeptBodyOld(String name, String repoName) {
    return 'No se sabe de qué repositorio son estos ajustes. Esta copia de $name podrá leerlos entonces, también las contraseñas, y se perderá lo que configuraste en esta copia. Hazlo solo si confías en $repoName.';
  }

  @override
  String extKeptUsed(String name) {
    return '$name ya los usa';
  }

  @override
  String get titleChannelDetails => 'Detalles del canal';

  @override
  String playerQualityLowered(String quality, String better) {
    return 'Ahora en $quality. $better es demasiado para este dispositivo.';
  }

  @override
  String get titleDownloadByDebrid => 'Lo obtiene tu servicio debrid';

  @override
  String get titleDownloadAllByDebrid =>
      'Tu servicio debrid obtiene estos episodios';

  @override
  String titleDebridRefused(String service) {
    return '$service rechaza el código';
  }

  @override
  String titleDebridRefusedWay(
    String settings,
    String accounts,
    String debrid,
  ) {
    return 'Introdúcelo de nuevo en $settings › $accounts › $debrid.';
  }

  @override
  String extRowMoved(String name) {
    return 'Ahora se actualiza desde $name';
  }

  @override
  String get extAboutProvider => 'Acerca de este proveedor';

  @override
  String extHubPaused(String system) {
    return '$system desactivado · sin actualizaciones';
  }

  @override
  String get extNuvioSwitch => 'Scrapers de Nuvio';

  @override
  String get extNuvioOn =>
      'Buscan fuentes de películas y series, junto con tus otras extensiones.';

  @override
  String get extNuvioOff =>
      'Desactivado: no se busca en ningún scraper. No se elimina nada.';

  @override
  String get extLeftForgetOne => 'Eliminar ajustes';

  @override
  String get extLeftForget => 'Eliminar ajustes';

  @override
  String extLeftBehind(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString proveedores dejaron ajustes',
      one: '$countString proveedor dejó ajustes',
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
      other: '$countString dejaron ajustes',
      one: '$countString dejó ajustes',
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
      other: '¿Eliminar los ajustes de $countString proveedores?',
      one: '¿Eliminar los ajustes de $countString proveedor?',
    );
    return '$_temp0';
  }

  @override
  String get extLeftBody =>
      'También se eliminan las contraseñas. Esto no se puede deshacer.';

  @override
  String extLeftForgotten(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Se eliminaron los ajustes de $countString proveedores',
      one: 'Se eliminaron los ajustes de $countString proveedor',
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
      other: 'No se pudieron eliminar los ajustes de $countString proveedores',
      one: 'No se pudieron eliminar los ajustes de $countString proveedor',
    );
    return '$_temp0';
  }

  @override
  String get extLeftNone => 'Ya no quedan ajustes que eliminar';

  @override
  String extHubUpdatingExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Actualizando $countString extensiones…',
      one: 'Actualizando $countString extensión…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineExtensions => 'Sin conexión · lo instalado funciona';

  @override
  String get extHubAutomaticExtensions => 'Actualización automática';

  @override
  String extCountExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString extensiones',
      one: '$countString extensión',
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
      other: 'Buscar en $countString extensiones',
      one: 'Buscar en $countString extensión',
      zero: 'Buscar extensiones',
    );
    return '$_temp0';
  }

  @override
  String extNoMatchExtensions(String query) {
    return 'Ninguna extensión coincide con “$query”';
  }

  @override
  String get extNothingInstalledExtensions =>
      'Aún no hay nada instalado. Abre uno de los repositorios de abajo para instalar extensiones.';

  @override
  String get extFirstRunExtensionsTitle =>
      'Añade un repositorio para tener extensiones';

  @override
  String get extFirstRunExtensionsBody =>
      'Los repositorios ofrecen las extensiones que puedes instalar. Pega una dirección o escribe un código.';

  @override
  String extRemoveRepoGoesExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Se eliminan el repositorio y las $countString extensiones instaladas desde él.',
      one:
          'Se eliminan el repositorio y $countString extensión instalada desde él.',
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
          '$countString extensiones se conservan, pero ya no reciben actualizaciones.',
      one:
          '$countString extensión se conserva, pero ya no recibe actualizaciones.',
    );
    return '$_temp0';
  }

  @override
  String get extAboutExtension => 'Acerca de esta extensión';

  @override
  String get extAboutScraper => 'Acerca de este scraper';

  @override
  String extRemoveBodyBookmarks(String name) {
    return 'Los marcadores de $name se conservan.';
  }

  @override
  String get extAddHelpLink =>
      'Pega una dirección o un enlace cloudstreamrepo://, o escribe un código.';

  @override
  String get extAddsRepositories => 'Sirve para añadir repositorios';

  @override
  String extNamesAndMore(String names, int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$names y $countString más';
  }

  @override
  String extRowNewerPaused(String version, String system) {
    return 'La versión $version está lista. Se instalará cuando actives $system.';
  }

  @override
  String extAddedBy(String name) {
    return 'Añadido por $name';
  }

  @override
  String extOpenSite(String host) {
    return 'Abrir $host';
  }

  @override
  String extSupportCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Soporte ($countString)';
  }

  @override
  String get extWindowOpening => 'Abriendo ajustes…';

  @override
  String get extWindowOpeningMessages => 'Abriendo mensajes…';

  @override
  String get extWindowNone => 'Ya no tiene ventana de ajustes';

  @override
  String get extWindowNoMessages => 'Ya no hay mensajes';

  @override
  String get extWindowNotOpened => 'No se pudo abrir su ventana';

  @override
  String get extWindowApplying => 'Aplicando ajustes…';

  @override
  String get extWindowApplied => 'Ajustes aplicados';

  @override
  String get extWindowNotApplied => 'Se guardó, pero ahora no se carga';

  @override
  String get extWindowStopped => 'Su ventana dejó de funcionar';

  @override
  String extWhy(String what, String why) {
    return '$what: $why';
  }

  @override
  String get libraryOnlyOneHere =>
      'Este dispositivo tiene poca memoria RAM: solo una descarga y una conexión';

  @override
  String get extFormPassword => 'Hay una contraseña guardada';

  @override
  String get extFormPasswordShut =>
      'Hay una contraseña guardada, pero ahora no se puede leer';

  @override
  String get extFormPasswordLost =>
      'La contraseña guardada ya no se puede leer';

  @override
  String get extFormPasswordReplace => 'Cambiar';

  @override
  String get extFormPasswordRemove => 'Eliminar';

  @override
  String get extFormPasswordGoes => 'Se eliminará al guardar';

  @override
  String get extFormPasswordEmpty =>
      'Deja el campo vacío para conservar la contraseña guardada.';

  @override
  String get extFormNoNumber => 'Esto no es un número';

  @override
  String get extFormNotChosen => 'Sin elegir';

  @override
  String get extFormDefaults => 'Usar valores predeterminados';

  @override
  String get extFormShut =>
      'Ahora no se puede leer la contraseña guardada porque el almacenamiento protegido de este dispositivo no responde. Hasta que se pueda, este scraper no funciona.';

  @override
  String get extFormLost =>
      'Algunos de sus ajustes guardados ya no se pueden leer en este dispositivo. Este scraper no funciona hasta que los introduzcas de nuevo y guardes.';

  @override
  String get extFormKeyShut =>
      'No se pudo guardar: el almacenamiento protegido de este dispositivo no responde. Tus cambios siguen aquí. Inténtalo de nuevo o elige “Guardar igualmente”: entonces tendrás que volver a introducir todas las demás contraseñas que guardaste para los scrapers.';

  @override
  String get extFormUnread =>
      'Ahora no se pueden leer sus ajustes guardados. Se conservan.';

  @override
  String extFormNoFields(String reason) {
    return '$reason. Sus ajustes guardados se conservan.';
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
      other: '$countString activados',
      one: '$countString activado',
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
      other: '$countString eliminados',
      one: '$countString eliminado',
    );
    return '$_temp0';
  }

  @override
  String get extNotCheckedNow => 'sin comprobar';

  @override
  String extSearchHintScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Buscar en $countString scrapers',
      one: 'Buscar en $countString scraper',
      zero: 'Buscar scrapers',
    );
    return '$_temp0';
  }

  @override
  String extNoMatchScrapers(String query) {
    return 'Ningún scraper coincide con “$query”';
  }

  @override
  String get extNothingOn =>
      'No hay ningún scraper activado. Abre uno de los repositorios de abajo para activar algunos.';

  @override
  String get extFirstRunScrapersTitle =>
      'Añade un repositorio para tener scrapers';

  @override
  String get extFirstRunScrapersBody =>
      'Los repositorios ofrecen los scrapers que puedes activar. Pega la dirección de uno.';

  @override
  String extHubUpdatingScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Actualizando $countString scrapers…',
      one: 'Actualizando $countString scraper…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineScrapers => 'Sin conexión · scrapers sin cambios';

  @override
  String get extHubAutomaticScrapers => 'Actualización automática';

  @override
  String get extTest => 'Probar';

  @override
  String get extTesting => 'Probando…';

  @override
  String extTestSources(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString fuentes',
      one: '$countString fuente',
    );
    return '$_temp0';
  }

  @override
  String extTestHeight(String height) {
    return 'hasta ${height}p';
  }

  @override
  String get extTestNone => 'Sin fuentes para el título de prueba';

  @override
  String get extTestNoneWhy =>
      'Puede que un scraper de un sitio pequeño o regional simplemente no lo tenga';

  @override
  String get extTestFailed => 'La prueba falló';

  @override
  String extTestFailedWhy(String reason) {
    return 'La prueba falló: $reason';
  }

  @override
  String get extPasswordMissing => 'Falta su contraseña';

  @override
  String get extPasswordMissingWhy =>
      'Este dispositivo no puede leer la contraseña guardada. Introdúcela de nuevo en los ajustes del scraper.';

  @override
  String extLeftOut(String name) {
    return 'No puede funcionar junto a $name';
  }

  @override
  String get extLeftOutWhy =>
      'Solo uno de los dos puede estar activado. Para usar este, hay que desactivar el otro';

  @override
  String get extBadgeOffByDefault => 'Desactivado por defecto';

  @override
  String get extBadgeLimited => 'Limitado';

  @override
  String get extBadgeNotHere => 'No funciona aquí';

  @override
  String get extMarkOffByDefault =>
      'Su autor lo deja desactivado hasta que tú lo actives';

  @override
  String get extMarkLimited => 'Su autor dice que encuentra pocas fuentes';

  @override
  String get extMarkNotHere =>
      'Su autor lo hizo para otro tipo de dispositivos, así que aquí no se puede activar';

  @override
  String get extDetailFormats => 'Formatos';

  @override
  String get extTurnAllOn => 'Activar todos';

  @override
  String get extTurnAllOff => 'Desactivar todos';

  @override
  String extTurnedOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString scrapers activados',
      one: '$countString scraper activado',
      zero: 'Ya estaban todos activados',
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
      other: '$countString scrapers desactivados',
      one: '$countString scraper desactivado',
      zero: 'Ya estaban todos desactivados',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveScrapers =>
      'Sus scrapers se eliminan de este dispositivo, con sus ajustes y contraseñas. Los ajustes que también usa un scraper de otro repositorio se conservan.';

  @override
  String extRemoveScrapersOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$countString de los scrapers de este repositorio están activados.',
      one: '$countString de los scrapers de este repositorio está activado.',
      zero: 'Ninguno de los scrapers de este repositorio está activado.',
    );
    return '$_temp0';
  }

  @override
  String get extAddHelpAddress =>
      'Pega la dirección del manifiesto de un repositorio de Nuvio.';

  @override
  String get extAddFieldAddress => 'Dirección del repositorio';

  @override
  String get libraryFolderLost =>
      'Se guardará en los archivos propios de SkyStream. La app ya no puede usar tu carpeta de descargas anterior.';

  @override
  String migrationPartFailed(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'No se pudieron transferir tus ajustes.',
      'secrets': 'No se pudieron transferir tus credenciales.',
      'history': 'No se pudo transferir tu historial de visualización.',
      'library': 'No se pudieron transferir tus marcadores.',
      'downloads': 'No se pudieron transferir tus descargas.',
      'extensionData':
          'No se pudo transferir lo que guardaron tus extensiones.',
      'extensions': 'No se pudieron transferir tus extensiones.',
      'other': 'No se pudo transferir una parte de tu biblioteca.',
    });
    return '$_temp0';
  }

  @override
  String get migrationPartHint =>
      'Inténtalo de nuevo u omite esta parte. Se queda en este dispositivo.';

  @override
  String migrationStoppedAt(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'Se detuvo en tus ajustes.',
      'secrets': 'Se detuvo en tus credenciales.',
      'history': 'Se detuvo en tu historial de visualización.',
      'library': 'Se detuvo en tus marcadores.',
      'downloads': 'Se detuvo en tus descargas.',
      'extensionData': 'Se detuvo en lo que guardaron tus extensiones.',
      'extensions': 'Se detuvo en tus extensiones.',
      'other': 'Se detuvo en una parte de tu biblioteca.',
    });
    return '$_temp0 Inténtalo de nuevo u omite esta parte. Se queda en este dispositivo.';
  }

  @override
  String get migrationStoppedAgain =>
      'Inténtalo de nuevo u omite el resto. Se queda en este dispositivo.';

  @override
  String get migrationNoRoom => 'No queda espacio en este dispositivo.';

  @override
  String get migrationNoRoomHint =>
      'Libera espacio e inténtalo de nuevo. O abre SkyStream ahora: volverá a intentarlo la próxima vez que se inicie.';

  @override
  String get migrationNoRoomOnly => 'Libera espacio e inténtalo de nuevo.';

  @override
  String get migrationNotRead =>
      'La actualización de tu biblioteca no terminó.';

  @override
  String get migrationNotReadHint =>
      'Inténtalo de nuevo. O abre SkyStream ahora: volverá a intentarlo la próxima vez que se inicie.';

  @override
  String get migrationTryAgain => 'Reintentar';

  @override
  String get migrationContinue => 'Omitir parte';

  @override
  String get migrationContinueRest => 'Omitir el resto';

  @override
  String get migrationNotNow => 'Ahora no';

  @override
  String get importNewsTitle =>
      'No todo se transfirió desde la versión anterior';

  @override
  String importNewsPart(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'Ajustes',
      'secrets': 'Credenciales',
      'history': 'Historial de visualización',
      'library': 'Marcadores',
      'downloads': 'Descargas',
      'extensionData': 'Lo que guardaron las extensiones',
      'extensions': 'Extensiones',
      'other': 'Una parte de tu biblioteca',
    });
    return '$_temp0';
  }

  @override
  String importNewsStays(String settings, String app) {
    return 'Los datos de la versión anterior siguen en este dispositivo. Inténtalo de nuevo ahora o más tarde en $settings › $app.';
  }

  @override
  String importNewsExtensions(int count, String settings) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Hay que instalar de nuevo $count extensiones',
      one: 'Hay que instalar de nuevo $count extensión',
    );
    return '$_temp0 desde $settings.';
  }

  @override
  String importNewsSignIns(String settings, String accounts) {
    return 'Si habías iniciado sesión en servicios de seguimiento, hazlo de nuevo en $settings › $accounts.';
  }

  @override
  String get homeNoPageBody =>
      'Tus extensiones no tienen página para Inicio. Encuentra títulos en Explorar o en Buscar.';

  @override
  String get extAddonsTitle => 'Tus complementos';

  @override
  String get extAddonsOrder =>
      'Se consultan en este orden. Los detalles de un título vienen del primero que los tenga.';

  @override
  String get extAddonsNone =>
      'Aún no hay complementos. Añade uno por su dirección o elige uno de los de abajo.';

  @override
  String get extAddonLink => 'Enlace del complemento';

  @override
  String get extAddonHelp =>
      'Pega la dirección de un complemento o su enlace stremio://. Si lo configuras en su sitio web, copia después el enlace de su botón Install.';

  @override
  String get extAddonCatalogs => 'Catálogos';

  @override
  String extAddonAnswered(String when) {
    return 'Respondió $when';
  }

  @override
  String extAddonNoAnswer(String when, String reason) {
    return 'Sin respuesta ($when): $reason';
  }

  @override
  String get extAddonNeedsSetup => 'Sin configurar';

  @override
  String get extAddonOffHelps =>
      'Desactivado. Aún da detalles y búsqueda a otros complementos.';

  @override
  String get extAddonSetUp => 'Configurar';

  @override
  String extAddonSetUpNamed(String name) {
    return 'Configurar $name';
  }

  @override
  String extAddonSetUpElsewhere(String host) {
    return 'Configúralo en $host desde un teléfono o PC y luego añade el enlace que te dé.';
  }

  @override
  String get extAddonConfigure => 'Configurar en la web';

  @override
  String get extAddonAgain => 'Añadir de nuevo';

  @override
  String extAddonAgainNamed(String name) {
    return 'Añadir $name de nuevo';
  }

  @override
  String extAddonPriority(int place, int count) {
    return 'Prioridad $place de $count';
  }

  @override
  String get extAddonMoveUp => 'Mover arriba';

  @override
  String get extAddonMoveDown => 'Mover abajo';

  @override
  String get extAddonCheck => 'Comprobar este complemento';

  @override
  String get extAddonHelps => 'Ayudar a otros complementos';

  @override
  String get extAddonHelpsLine =>
      'Da detalles y búsqueda donde otros complementos no los tienen. Sin esto, algunos títulos no se abren.';

  @override
  String get extAddonRemoveBody =>
      'Se eliminan sus catálogos y fuentes. Tus marcadores de este complemento se conservan, y se abren si otro tiene esos títulos.';

  @override
  String get extAddonRemoveHelps =>
      'Sigue dando detalles y búsqueda a otros complementos.';

  @override
  String extAddonReplaced(String name) {
    return 'Se actualizó $name. La configuración nueva sustituyó a la anterior.';
  }

  @override
  String get extAddonServer => 'Servidor';

  @override
  String get extAddonGives => 'Qué ofrece';

  @override
  String get extAddonAbout => 'Acerca de este complemento';

  @override
  String extAddonSearchHint(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Buscar en $count complementos',
      one: 'Buscar en $count complemento',
      zero: 'Buscar un complemento',
    );
    return '$_temp0';
  }

  @override
  String extAddonNoMatch(String query) {
    return 'Ningún complemento coincide con “$query”';
  }

  @override
  String get extAboutCinemeta =>
      'Las listas de películas y series de Stremio, con sus detalles';

  @override
  String get extAboutOpenSubtitles => 'Subtítulos en muchos idiomas';

  @override
  String get extDiscoverTitle => 'Descubrir';

  @override
  String extDiscoverFailed(String reason) {
    return 'No se pudo cargar Descubrir: $reason';
  }

  @override
  String get extDiscoverEmpty => 'La lista de Stremio está vacía ahora mismo.';

  @override
  String get extDiscoverOffline =>
      'No tienes conexión. Inténtalo de nuevo cuando la tengas.';

  @override
  String get extDiscoverUnread =>
      'No se pudo leer la lista de Stremio. Inténtalo más tarde.';

  @override
  String extHubCheckingAddons(int done, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: 'Comprobando $done de $total complementos…',
      one: 'Comprobando $total complemento…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineAddons => 'Sin conexión · no funcionan sin ella';

  @override
  String extHubNotCheckedAddons(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'No se pudieron comprobar $count complementos',
      one: 'No se pudo comprobar $count complemento',
    );
    return '$_temp0';
  }

  @override
  String get extHubAutomaticAddons => 'Actualización automática';

  @override
  String get extUpdateWebView => 'Actualizar WebView';

  @override
  String get libraryAllDownloads => 'Todas las descargas';

  @override
  String extHomeShows(String name) {
    return 'Ahora Inicio muestra $name';
  }

  @override
  String get extAddonOnExplore => 'Sus catálogos están en Explorar';

  @override
  String get extensionPageAsks => 'Una página web';

  @override
  String get extListInstalled => 'Todo lo instalado';

  @override
  String get extReposInUse => 'En uso';

  @override
  String get extReposMore => 'Otros repositorios';

  @override
  String extSearchRepositories(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Buscar en $countString repositorios',
      one: 'Buscar en $countString repositorio',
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

    return 'Instalado: $countString de $totalString';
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
      other: '$countString de $totalString activados',
      one: '$countString de $totalString activado',
    );
    return '$_temp0';
  }

  @override
  String playerSubtitleKeyRefused(
    String service,
    String settings,
    String accounts,
  ) {
    return '$service no acepta tu clave. Introdúcela de nuevo en $settings › $accounts.';
  }

  @override
  String playerSubtitleSignInRefused(
    String service,
    String settings,
    String accounts,
  ) {
    return '$service no acepta tu nombre o tu contraseña. Introdúcelos de nuevo en $settings › $accounts.';
  }

  @override
  String get extReposFollowed => 'Listas que sigues';

  @override
  String playerQualityLoweredSlow(String quality, String better) {
    return 'Ahora en $quality. La conexión es demasiado lenta para $better.';
  }

  @override
  String playerSourceChangedSlow(String source, String before) {
    return 'Ahora desde $source. $before tardaba demasiado en cargar.';
  }

  @override
  String playerTooSlowOffer(String options, String tab) {
    return 'Esta fuente carga demasiado lento. Otras: $options › $tab';
  }

  @override
  String playOnDevice(String name) {
    return 'Reproducir en $name';
  }

  @override
  String playOnSent(String name) {
    return 'Enviado a $name';
  }

  @override
  String playOnNotReached(String name) {
    return '$name no responde. Abre SkyStream en ese dispositivo; ambos tienen que estar en la misma red Wi-Fi.';
  }

  @override
  String playOnRefused(String name) {
    return '$name no pudo abrir este título.';
  }

  @override
  String get phoneRemote => 'Control desde el teléfono';

  @override
  String get phoneRemoteLineHere =>
      'Usa un teléfono para controlar SkyStream aquí';

  @override
  String get phoneRemoteLinePhone => 'Controla SkyStream en tu TV o PC';

  @override
  String get remoteAllow => 'Permitir que los teléfonos controlen SkyStream';

  @override
  String get remoteAllowLine => 'Por tu red doméstica, sin internet';

  @override
  String get remoteStepNetwork =>
      'Conecta el teléfono a la misma red doméstica.';

  @override
  String remoteStepOpen(String settings, String page) {
    return 'En el teléfono, abre SkyStream y ve a $settings › $page.';
  }

  @override
  String remoteStepChoose(String name) {
    return 'Elige allí $name y escribe este código:';
  }

  @override
  String get remoteScan =>
      'O escanea este código QR con la cámara del teléfono.';

  @override
  String get remoteQrCode => 'Código QR para conectar un teléfono';

  @override
  String remoteAddressHere(String address) {
    return '¿El teléfono no lo encuentra? Escribe allí esta dirección: $address';
  }

  @override
  String get remoteCodeSpent => 'Se recibieron demasiados códigos incorrectos.';

  @override
  String get remotePhones => 'Teléfonos';

  @override
  String get remotePhoneUnnamed => 'Un teléfono';

  @override
  String get remoteForgetPhone =>
      'No podrá controlar SkyStream aquí hasta que lo conectes de nuevo.';

  @override
  String get remoteForgetDevice =>
      'Este teléfono no podrá controlar ese dispositivo hasta que los conectes de nuevo.';

  @override
  String get remoteNotSeen =>
      'Los teléfonos no pueden encontrar este dispositivo por sí solos. Escribe su dirección en el teléfono.';

  @override
  String get remoteNotAllowed =>
      'SkyStream no tiene permiso para buscar dispositivos en tu red. Permítelo en los ajustes de este dispositivo, en Red local.';

  @override
  String get remoteNotOpened =>
      'No se pudo activar el control desde el teléfono.';

  @override
  String get remoteNoNetwork =>
      'Este dispositivo no está en una red doméstica.';

  @override
  String get remoteWindows =>
      '¿No se conecta ningún teléfono? Configura esta red como privada en Windows. Si no basta, un administrador tiene que permitir SkyStream en el firewall.';

  @override
  String get remoteYourDevices => 'Tus dispositivos';

  @override
  String get remoteNearby => 'En esta red';

  @override
  String get remoteLooking => 'Buscando TV y PC…';

  @override
  String remoteHowTo(String settings, String page) {
    return 'En tu TV o PC, abre SkyStream, ve a $settings › $page y activa la opción. Ambos dispositivos tienen que estar en la misma red Wi-Fi. No funciona en redes que aíslan los dispositivos, como las de los hoteles.';
  }

  @override
  String get remoteTypeAddress => 'Escribir una dirección';

  @override
  String get remoteTypeAddressLine =>
      'Aparece en tu TV o PC, debajo del código';

  @override
  String get remoteAddress => 'Dirección';

  @override
  String get remoteAddressWrong =>
      'Esa no es una dirección de una red doméstica';

  @override
  String get remoteNobodyThere => 'SkyStream no responde en esta dirección';

  @override
  String remoteCodeHelp(String name) {
    return 'Escribe los seis dígitos que muestra $name.';
  }

  @override
  String get remoteConnect => 'Conectar';

  @override
  String remoteInvite(String name) {
    return '¿Conectar este teléfono a $name?';
  }

  @override
  String get remoteInviteBody => 'Así podrá controlar SkyStream allí.';

  @override
  String remoteInviteKnown(String name) {
    return 'Ya hay conexión con $name. Conecta de nuevo solo si acabas de escanear el código en su pantalla.';
  }

  @override
  String get remoteWrongCode =>
      'El código no es correcto. Mira la pantalla y escríbelo de nuevo.';

  @override
  String remoteShowsNone(String name, String settings, String page) {
    return '$name no muestra ningún código ahora. Abre allí $settings › $page.';
  }

  @override
  String remoteBusy(String name) {
    return '$name se está conectando con otro teléfono. Inténtalo de nuevo en un momento.';
  }

  @override
  String remoteForgotten(String name) {
    return '$name ya no reconoce este teléfono. Conéctalo de nuevo.';
  }

  @override
  String remoteVersions(String name) {
    return 'Actualiza SkyStream en este teléfono y en $name.';
  }

  @override
  String remoteConnecting(String name) {
    return 'Conectando con $name…';
  }

  @override
  String remotePlayingOn(String name) {
    return 'Reproduciendo en $name';
  }

  @override
  String remoteTitleLooking(String title) {
    return 'Buscando $title…';
  }

  @override
  String remoteTitleMissing(String title) {
    return 'Ninguna de tus extensiones tiene $title.';
  }

  @override
  String get remoteButtons => 'Botones';

  @override
  String get remoteKeyboard => 'Teclado';

  @override
  String remoteTypeOn(String name) {
    return 'Escribir en $name';
  }

  @override
  String get remoteTypeHidden =>
      'Lo que ya hay escrito allí no se muestra aquí.';

  @override
  String get remoteUp => 'Arriba';

  @override
  String get remoteDown => 'Abajo';

  @override
  String get profiles => 'Perfiles';

  @override
  String get profilesLine => 'Cada persona con su historial y sus marcadores';

  @override
  String get profilesNote =>
      'Cada perfil tiene su propio historial, sus marcadores y sus cuentas de seguimiento.';

  @override
  String get profilesSwitch =>
      'Para cambiar de perfil, pulsa la imagen de la parte superior de Inicio.';

  @override
  String get profileSwitch => 'Cambiar de perfil';

  @override
  String get profileWho => '¿Quién está viendo?';

  @override
  String get profileAdd => 'Añadir perfil';

  @override
  String get profilesEdit => 'Editar perfiles';

  @override
  String get profileEdit => 'Editar perfil';

  @override
  String get profileFirst => 'Perfil 1';

  @override
  String profileLocked(String name) {
    return '$name, con PIN';
  }

  @override
  String get profileName => 'Nombre';

  @override
  String get profileNameNeeded => 'Escribe un nombre';

  @override
  String profileNameLong(int count) {
    return 'Máximo $count caracteres';
  }

  @override
  String profilesFull(int count) {
    return 'En este dispositivo caben $count perfiles';
  }

  @override
  String get profilePin => 'PIN';

  @override
  String get profilePinAsked => 'Se pide al abrir este perfil';

  @override
  String get profilePinChange => 'Cambiar PIN';

  @override
  String profilePinOf(String name) {
    return 'PIN de $name';
  }

  @override
  String get profilePinChoose => 'Elige un PIN';

  @override
  String get profilePinAgain => 'Escríbelo otra vez';

  @override
  String get profilePinDiffers =>
      'Los dos PIN no coinciden. Elige uno de nuevo.';

  @override
  String get profilePinNote => 'Cuatro dígitos';

  @override
  String profilePinWrong(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'PIN incorrecto. Quedan $count intentos',
      one: 'PIN incorrecto. Queda $count intento',
    );
    return '$_temp0';
  }

  @override
  String profilePinWait(String time) {
    return 'Demasiados PIN incorrectos. Inténtalo de nuevo en $time';
  }

  @override
  String profilePinDigits(int count, int all) {
    return '$count de $all dígitos';
  }

  @override
  String get profilePinDelete => 'Borrar el último dígito';

  @override
  String get profilePinForgot => '¿Olvidaste el PIN?';

  @override
  String profileForgetTitle(String name) {
    return '¿Eliminar el perfil $name de este dispositivo?';
  }

  @override
  String profileEmptyTitle(String name) {
    return '¿Vaciar el perfil $name en este dispositivo?';
  }

  @override
  String get profileForgetBody =>
      'Un PIN olvidado no se puede mostrar ni omitir. Se eliminarán de este dispositivo el historial del perfil, sus marcadores, sus marcas de visto y sus credenciales de los servicios de seguimiento.';

  @override
  String get profileForget => 'Eliminar';

  @override
  String get profileEmpty => 'Vaciar';

  @override
  String get profileDelete => 'Eliminar perfil';

  @override
  String profileDeleteTitle(String name) {
    return '¿Eliminar el perfil $name?';
  }

  @override
  String get profilesResetOthers =>
      'Los demás perfiles de este dispositivo se eliminarán, con todo lo que contienen.';

  @override
  String get profileDeleteBody =>
      'Se eliminarán el historial del perfil, sus marcadores, sus marcas de visto y sus credenciales de los servicios de seguimiento, también en tus otros dispositivos si están sincronizados.';

  @override
  String get profileKeptApart => 'Propio de cada perfil';

  @override
  String get profileOwnHistory => 'Historial, marcadores y marcas de visto';

  @override
  String get profileOwnHistoryNote => 'Cada perfil tiene los suyos';

  @override
  String get profileOwnTrackers => 'Cuentas de seguimiento';

  @override
  String get profileShared =>
      'Las extensiones, las descargas y los ajustes de la app son los mismos para todos en este dispositivo.';

  @override
  String get profilePinIsALock =>
      'Un PIN evita que otras personas entren en un perfil. No cifra nada.';

  @override
  String get profileFaceSmile => 'Sonriendo';

  @override
  String get profileFaceLaugh => 'Riendo';

  @override
  String get profileFaceShades => 'Con gafas de sol';

  @override
  String get profileFaceSurprise => 'Con cara de sorpresa';

  @override
  String get profileFaceSquint => 'Con los ojos apretados';

  @override
  String get profileFaceWink => 'Guiñando un ojo';

  @override
  String get profileFaceSleep => 'Durmiendo';

  @override
  String get profileFaceTongue => 'Sacando la lengua';

  @override
  String get backupAndSync => 'Copia de seguridad y sincronización';

  @override
  String get backupAndSyncLine =>
      'Guarda tus datos en un archivo o recupéralos';

  @override
  String get backupAndSyncLineBoth =>
      'Tus datos, en tus dispositivos o en un archivo';

  @override
  String get backup => 'Copia de seguridad';

  @override
  String get backupSave => 'Guardar una copia';

  @override
  String get backupSaveLine =>
      'Historial, marcadores, extensiones y ajustes en un solo archivo';

  @override
  String get backupRestoreFrom => 'Restaurar desde un archivo';

  @override
  String get backupRestoreFromLine => 'Primero verás lo que contiene';

  @override
  String get backupUndo => 'Deshacer la última restauración';

  @override
  String get backupUndoLine => 'Posible hasta que se cierre SkyStream';

  @override
  String get backupProtect => 'Proteger con contraseña';

  @override
  String get backupOpenNote =>
      'Cualquiera que tenga el archivo puede leerlo. Por eso no incluye tus credenciales, tus claves API, las direcciones de los complementos ni lo que han guardado las extensiones.';

  @override
  String get backupSealedNote =>
      'Todo se guarda en el archivo, también tus credenciales. Sin la contraseña nadie puede abrirlo. No hay forma de restablecerla.';

  @override
  String get backupPasswordAgain => 'Contraseña, otra vez';

  @override
  String backupPasswordShort(int count) {
    return 'Mínimo $count caracteres';
  }

  @override
  String get backupPasswordDiffers => 'Las dos contraseñas no coinciden';

  @override
  String get backupNobody => 'Marca un perfil';

  @override
  String get backupSaveShort =>
      'Una credencial o una clave no se pudo leer y falta en el archivo.';

  @override
  String get backupSaved => 'Copia de seguridad guardada';

  @override
  String get backupSaveFailed => 'No se pudo guardar la copia de seguridad';

  @override
  String backupNoneFound(String folder) {
    return 'SkyStream no ve ninguna copia de seguridad en $folder';
  }

  @override
  String get backupOtherFile => 'Elegir otro archivo';

  @override
  String get backupNoWindow =>
      'Este dispositivo no tiene una ventana para elegir archivos.';

  @override
  String get backupNotOne =>
      'Este archivo no es una copia de seguridad de SkyStream.';

  @override
  String get backupNewer =>
      'Esta copia de seguridad es de una versión más reciente de SkyStream. Actualiza primero la app.';

  @override
  String get backupDamaged =>
      'Esta copia de seguridad está dañada o incompleta.';

  @override
  String get backupTooLarge =>
      'Es demasiado grande para una copia de seguridad.';

  @override
  String get backupOpenHelp =>
      'Esta copia de seguridad está protegida. Escribe la contraseña con la que se guardó.';

  @override
  String get backupOpen => 'Abrir copia de seguridad';

  @override
  String get backupWrongPassword => 'Esa no es la contraseña de esta copia';

  @override
  String get backupRestore => 'Restaurar';

  @override
  String backupFrom(String system, String date) {
    return 'Copia de seguridad de SkyStream ($system), $date';
  }

  @override
  String backupFromDate(String date) {
    return 'Copia de seguridad de SkyStream, $date';
  }

  @override
  String get backupTrust =>
      'Restaura solo una copia de seguridad que hayas hecho tú o en la que confíes.';

  @override
  String get backupHistory => 'Historial y marcas de visto';

  @override
  String backupTitles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count títulos',
      one: '$count título',
    );
    return '$_temp0';
  }

  @override
  String backupEpisodes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count episodios',
      one: '$count episodio',
    );
    return '$_temp0';
  }

  @override
  String backupRepositories(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count repositorios',
      one: '$count repositorio',
    );
    return '$_temp0';
  }

  @override
  String get backupSettingsHold => 'Reproductor, subtítulos, red y más';

  @override
  String get backupAccountsHold => 'Credenciales, contraseñas y claves API';

  @override
  String get backupAccountsNone =>
      'Solo en una copia de seguridad con contraseña';

  @override
  String get backupNone => 'Nada en esta copia de seguridad';

  @override
  String get backupHere => 'Lo que hay ahora en este dispositivo';

  @override
  String get backupKeep => 'Conservar y añadir';

  @override
  String get backupKeepNote =>
      'Todo lo que hay aquí se conserva. Si algo está en los dos sitios, cuenta lo más reciente.';

  @override
  String get backupReplace => 'Reemplazar';

  @override
  String get backupNotWhole =>
      'Una parte de este archivo falta o no se puede leer. Por eso solo se puede añadir a lo que hay aquí, y no se reemplaza nada.';

  @override
  String get backupReplaceNote =>
      'Lo que marques quedará igual que en la copia de seguridad. Lo que la copia de seguridad no tenga se eliminará de este dispositivo.';

  @override
  String get backupReplaceTitle => '¿Reemplazar lo que hay aquí?';

  @override
  String get backupCanUndo =>
      'Puedes deshacerlo hasta que se cierre SkyStream.';

  @override
  String get backupRestored => 'Copia de seguridad restaurada';

  @override
  String backupAdded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count elementos añadidos',
      one: '$count elemento añadido',
    );
    return '$_temp0';
  }

  @override
  String backupChanged(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count modificados',
      one: '$count modificado',
    );
    return '$_temp0';
  }

  @override
  String backupRemoved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count eliminados',
      one: '$count eliminado',
    );
    return '$_temp0';
  }

  @override
  String get backupNothingNew => 'Ya estaba todo aquí.';

  @override
  String backupUnread(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'No se pudieron leer $count elementos.',
      one: 'No se pudo leer $count elemento.',
    );
    return '$_temp0';
  }

  @override
  String backupAddonsByHand(String names) {
    return 'Vuelve a añadir tú estos repositorios y complementos; sus direcciones no están en el archivo: $names';
  }

  @override
  String get backupStartsAnew =>
      'SkyStream se reiniciará ahora para que se apliquen las credenciales.';

  @override
  String get backupRestoreFailed =>
      'No se recuperó todo. Inténtalo de nuevo o deshazlo en Copia de seguridad y sincronización.';

  @override
  String get backupUndoTitle => '¿Deshacer la última restauración?';

  @override
  String get backupUndoBody =>
      'Lo que la copia de seguridad trajo o cambió volverá a estar como antes. Lo que hayas cambiado desde entonces se conserva. Las extensiones que se instalaron también se conservan.';

  @override
  String get backupUndoKeepsAccounts =>
      'Tus credenciales se quedan como están ahora, porque no se pudieron leer todas antes de la restauración.';

  @override
  String get backupUndone => 'Restauración deshecha';

  @override
  String get collections => 'Colecciones';

  @override
  String get collectionsAllBookmarks => 'Todos los marcadores';

  @override
  String get collectionNew => 'Nueva colección';

  @override
  String get collectionAdd => 'Añadir a una colección';

  @override
  String collectionTitles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count títulos',
      one: '$count título',
      zero: 'Aún no hay títulos',
    );
    return '$_temp0';
  }

  @override
  String get collectionName => 'Nombre';

  @override
  String collectionNameFault(int count) {
    return 'Ponle un nombre de hasta $count caracteres.';
  }

  @override
  String get collectionRename => 'Cambiar nombre';

  @override
  String get collectionChangeOrder => 'Cambiar el orden';

  @override
  String get collectionOrderByRemote =>
      'Pulsa OK para tomar un título, muévelo con las flechas y vuelve a pulsar OK.';

  @override
  String get fieldPressOk => 'Pulsa OK para escribir';

  @override
  String get collectionOrderByHand =>
      'Arrastra los títulos para ponerlos en el orden que quieras.';

  @override
  String collectionPlace(int number, int count) {
    return '$number de $count';
  }

  @override
  String collectionDeleteAsk(String name) {
    return '¿Eliminar “$name”?';
  }

  @override
  String get collectionDeleteKeeps =>
      'Sus títulos se conservan en tus marcadores.';

  @override
  String get collectionTakeOut => 'Quitar de esta colección';

  @override
  String collectionAdded(String name) {
    return 'Añadido a “$name”';
  }

  @override
  String collectionTakenOut(String name) {
    return 'Quitado de “$name”';
  }

  @override
  String get collectionEmpty =>
      'Para añadir un título, elige “Añadir a una colección” en su menú.';

  @override
  String get sync => 'Sincronización';

  @override
  String get syncLine =>
      'Historial, marcadores, marcas de visto, extensiones y ajustes. Se cifran antes de salir de este dispositivo.';

  @override
  String get syncLater =>
      'Ahora no se puede conectar con el servidor. La app volverá a intentarlo por sí sola.';

  @override
  String get syncWaiting =>
      'Conectado. Abre SkyStream también en tu otro dispositivo para que sus datos puedan llegar aquí.';

  @override
  String get syncGone =>
      'La sincronización ha terminado: se finalizó desde otro dispositivo o este no se usó durante mucho tiempo. Lo que hay aquí se conserva. Para seguir, actívala de nuevo o introduce un código.';

  @override
  String get syncTooOld =>
      'Otro dispositivo tiene una versión más reciente de SkyStream. Actualiza la app en este para seguir sincronizando.';

  @override
  String get syncStuck =>
      'La sincronización no puede continuar: el almacén de contraseñas de este dispositivo está bloqueado o no queda espacio. La app volverá a intentarlo por sí sola.';

  @override
  String get syncHeld =>
      'La sincronización está en pausa porque SkyStream no se inició bien la última vez. Cierra la app, ábrela de nuevo y vuelve a intentarlo.';

  @override
  String get syncNotKept =>
      'Este dispositivo no pudo guardar la clave de la sincronización. Puede que su almacén de contraseñas esté bloqueado: desbloquéalo o reinicia el dispositivo e inténtalo de nuevo.';

  @override
  String get syncKeyUnprotected =>
      'El almacenamiento protegido de este dispositivo no admite la clave de la sincronización de SkyStream, así que se guarda en el archivo de ajustes de la app. Quien lea ese archivo, como pueden hacer otros programas en un Mac, puede ver y cambiar lo que comparten tus dispositivos.';

  @override
  String get syncYourDevices => 'Tus dispositivos';

  @override
  String syncSynced(String when) {
    return 'Sincronizado $when';
  }

  @override
  String get syncThisDevice => 'Este dispositivo';

  @override
  String get syncPhone => 'Teléfono';

  @override
  String get syncTablet => 'Tableta';

  @override
  String get syncTv => 'TV';

  @override
  String get syncComputer => 'PC';

  @override
  String get syncAdd => 'Añadir dispositivo';

  @override
  String get syncAddLine => 'Muestra un código para escanear o escribir';

  @override
  String get syncPicture => 'Código QR con el código escrito al lado';

  @override
  String get syncScan => 'Escanea este código QR con el otro dispositivo';

  @override
  String syncOrType(String settings, String page, String enter) {
    return 'O ve allí a $settings › $page › $enter y escribe este código:';
  }

  @override
  String get syncOnce =>
      'Funciona una sola vez, durante los próximos 10 minutos';

  @override
  String get syncRanOut => 'Este código ha caducado.';

  @override
  String syncCame(String name) {
    return 'Dispositivo conectado: $name';
  }

  @override
  String get syncEnter => 'Introducir código';

  @override
  String get syncEnterLine => 'De un dispositivo que tiene tus datos';

  @override
  String syncEnterHelp(String settings, String page, String add) {
    return 'En el dispositivo que tiene tus datos, ve a $settings › $page › $add. Después, escribe aquí el código que muestra.';
  }

  @override
  String get syncConnecting => 'Conectando… Puede tardar unos segundos.';

  @override
  String get syncCodeShort =>
      'El código tiene 12 caracteres, entre letras y números';

  @override
  String get syncCodeWrong =>
      'Este código no funciona o ha dejado de funcionar. Cada código sirve una sola vez, durante 10 minutos: muestra uno nuevo en el otro dispositivo.';

  @override
  String get syncTooMany =>
      'Demasiados intentos desde tu red. Espera una hora e inténtalo de nuevo.';

  @override
  String get syncTooManyToday =>
      'Demasiados intentos desde tu red por hoy. Inténtalo de nuevo mañana.';

  @override
  String get syncFull =>
      'El servidor no tiene sitio para dispositivos nuevos en este momento. Inténtalo de nuevo otro día.';

  @override
  String get syncUnreachable =>
      'No se puede conectar con el servidor. Comprueba tu conexión o inténtalo más tarde. No se ha cambiado nada.';

  @override
  String get syncAskTitle =>
      '¿Compartir tus datos con los dispositivos vinculados a este código?';

  @override
  String get syncAskShared =>
      'A partir de ahora, este dispositivo y los vinculados al código compartirán entre sí el historial, los marcadores, las marcas de visto, los perfiles, las extensiones y los ajustes.';

  @override
  String get syncAskHistories =>
      'El historial de este dispositivo y el de los otros se unirán, y no se podrán volver a separar.';

  @override
  String syncAskProfile(String name) {
    return 'El perfil $name y el primer perfil de los otros dispositivos se convertirán en uno solo. Los historiales de ambos se unirán, y no se podrán volver a separar.';
  }

  @override
  String get syncAskStays =>
      'Las credenciales, las claves, las contraseñas y las descargas se quedan en este dispositivo.';

  @override
  String get syncAskOwn =>
      'Continúa solo si este código aparece en un dispositivo tuyo que tienes delante. Si te lo ha enviado alguien, esa persona vería lo que ves y podría cambiarlo, y sus extensiones llegarían a este dispositivo.';

  @override
  String get syncConnect => 'Conectar';

  @override
  String get syncJoined =>
      'Conectado. Lo que tienen tus otros dispositivos irá llegando en segundo plano.';

  @override
  String get syncAlready => 'Este dispositivo ya se sincroniza con otros';

  @override
  String syncAlreadyLine(String sync) {
    return 'Para conectarlo con otros dispositivos, desactiva primero “$sync” aquí.';
  }

  @override
  String get syncOffTitle => '¿Desactivar la sincronización?';

  @override
  String get syncOffLine =>
      'Lo que hay en este dispositivo se queda aquí, y los demás siguen sincronizándose sin él. También puedes terminar la sincronización en todos los dispositivos: en ese caso se elimina lo que guarda el servidor.';

  @override
  String get syncOffHere => 'Solo aquí';

  @override
  String get syncOffAll => 'Todos los dispositivos';

  @override
  String get syncAddons => 'Para añadir a mano';

  @override
  String syncAddonsBody(String page, String names) {
    return 'Sus direcciones pueden contener una clave personal, por eso no se sincronizan. Añádelos en $page: $names';
  }

  @override
  String get backupOthersToo =>
      'Tus otros dispositivos que se sincronizan con este también cambiarán.';

  @override
  String backupSyncIsEasier(String sync) {
    return 'Para llevar tus datos a otro dispositivo es más fácil usar “$sync”: no hace falta ningún archivo.';
  }

  @override
  String get settingsResetEndsSync =>
      'La sincronización termina en este dispositivo. Tus otros dispositivos conservan lo que tienen.';

  @override
  String get backupUndoConfirm => 'Deshacer restauración';

  @override
  String get discordStatus => 'Estado de Discord';

  @override
  String get discordStatusLine =>
      'Para que tus amigos vean en Discord lo que estás viendo';

  @override
  String get forYou => 'Para ti';

  @override
  String get forYouLine =>
      'Una fila en Inicio, elegida según lo que ves y tus marcadores';

  @override
  String get notInterested => 'No me interesa';

  @override
  String accountPageHelpOpen(String service) {
    return 'Abre la página de $service y autoriza allí a SkyStream.';
  }

  @override
  String get accountPageHelpTv =>
      'Escanea el código QR con tu teléfono, o ve a la dirección en cualquier dispositivo. Luego autoriza allí a SkyStream.';

  @override
  String accountPageNoBrowser(String address) {
    return 'No se abrió ningún navegador. Ve a $address en cualquier dispositivo.';
  }

  @override
  String get accountTmdbKeeps =>
      'Tu lista de pendientes y tus puntuaciones se conservan en TMDB.';

  @override
  String get tmdbWatchlist => 'Pendientes en TMDB';

  @override
  String get tmdbWatchlistAdd => 'Añadir a pendientes en TMDB';

  @override
  String get tmdbWatchlistRemove => 'Quitar de pendientes en TMDB';

  @override
  String get tmdbWatchlistEmpty =>
      'Para añadir un título, elige “Añadir a pendientes en TMDB” en su menú.';

  @override
  String get tmdbRate => 'Puntuar en TMDB';

  @override
  String get tmdbRatingRemove => 'Quitar puntuación';

  @override
  String get tmdbRatingRemoved => 'Puntuación quitada';

  @override
  String tmdbStars(int count) {
    return '$count de 10 estrellas';
  }

  @override
  String get debridServiceNames => 'Real-Debrid, AllDebrid, TorBox';

  @override
  String get importNewsDone => 'Ya está todo aquí';

  @override
  String get importNewsNotThisTime => 'Esta vez tampoco funcionó';

  @override
  String get importNewsStartsAnew =>
      'SkyStream se reiniciará ahora para mostrar lo que se transfirió.';

  @override
  String get titleOfflineSaved => 'Sin conexión · se muestran tus descargas';

  @override
  String get server => 'Servidor';

  @override
  String get serverLineOurs =>
      'La sincronización y “Ver en grupo” usan el servidor de SkyStream';

  @override
  String serverLineOwn(String server) {
    return 'La sincronización y “Ver en grupo” usan $server';
  }

  @override
  String get serverLineNone =>
      'Para la sincronización y “Ver en grupo”: un servidor propio';

  @override
  String get serverHelp =>
      'SkyStream cifra todo antes de que salga de este dispositivo. Si no quieres usar el servidor de SkyStream, puedes poner uno propio en internet gratis.';

  @override
  String get serverGuide => 'Cómo crear uno';

  @override
  String get serverUse => 'Usar este servidor';

  @override
  String get serverUseOurs => 'Usar el servidor de SkyStream';

  @override
  String get serverWantsHttps =>
      'Fuera de tu red doméstica, la dirección tiene que empezar por https://.';

  @override
  String get serverNotReached =>
      'El servidor no responde. Comprueba la dirección y tu conexión.';

  @override
  String get serverOther =>
      'En esta dirección hay algo, pero no es un servidor para SkyStream.';

  @override
  String get serverUnready =>
      'Este servidor no está configurado del todo o es demasiado antiguo. Vuelve a ejecutar la instalación en tu PC.';

  @override
  String get serverMoveTitle =>
      '¿Salir de la sincronización actual de este dispositivo?';

  @override
  String get serverMoveBody =>
      'Este dispositivo empieza una sincronización nueva con el otro servidor. Lo que hay en este dispositivo se queda. Tus demás dispositivos siguen juntos sin él. Añádelos después a la sincronización nueva.';

  @override
  String syncAskServer(String server) {
    return 'La sincronización de los otros dispositivos usa el servidor $server, no el de SkyStream. Este dispositivo usará entonces ese servidor, también para ver en grupo.';
  }

  @override
  String get syncAskServerOurs =>
      'La sincronización de los otros dispositivos usa el servidor de SkyStream. Este dispositivo volverá entonces a usarlo, también para ver en grupo.';

  @override
  String syncOtherServer(String server) {
    return 'Si tu otro dispositivo usa otro servidor, elige primero aquí el mismo en “$server”.';
  }

  @override
  String syncAddServer(String row, String server) {
    return 'Si vas a escribir el código, introduce antes allí, en “$row”, este servidor: $server';
  }

  @override
  String partyAskTitle(String server) {
    return '¿Conectar con $server?';
  }

  @override
  String get partyAskBody =>
      'Este grupo no está en el servidor de SkyStream, sino en uno que alguien gestiona por su cuenta. Quien lo gestiona ve tu dirección de internet y cuándo estás, pero no los títulos, los nombres ni los mensajes. Continúa solo si sabes quién te ha invitado.';

  @override
  String partyOn(String server) {
    return 'Este grupo está en el servidor $server.';
  }

  @override
  String get partyInviteLine =>
      'Envía la invitación a los demás o deja que escaneen la imagen. El código por sí solo no basta.';

  @override
  String get partyInviteCopy => 'Copiar invitación';

  @override
  String partyInvitationLink(String title, String link) {
    return '¿Ves $title conmigo en SkyStream? Abre este enlace, o abre Ajustes en SkyStream, elige “Unirse con un código” y pégalo allí: $link';
  }

  @override
  String get partyPasteInvitation =>
      'Si el grupo está en un servidor propio, pega aquí la invitación completa.';

  @override
  String get partyTryOurs => 'Buscar en el servidor de SkyStream';

  @override
  String get titleDownloadOnMobileData => 'Estás usando datos móviles.';
}
