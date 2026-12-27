// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Portuguese (`pt`).
class AppLocalizationsPt extends AppLocalizations {
  AppLocalizationsPt([String locale = 'pt']) : super(locale);

  @override
  String get appTitle => 'SkyStream';

  @override
  String get languageName => 'Português';

  @override
  String get home => 'Início';

  @override
  String get search => 'Procurar';

  @override
  String get explore => 'Explorar';

  @override
  String get exploreAnime => 'Explorar anime';

  @override
  String get library => 'Biblioteca';

  @override
  String get settings => 'Definições';

  @override
  String get extensions => 'Extensões';

  @override
  String get retry => 'Repetir';

  @override
  String get factoryReset => 'Repor Tudo';

  @override
  String get startupError => 'Erro de Arranque';

  @override
  String get general => 'Geral';

  @override
  String get recordWatchHistory => 'Gravar Histórico';

  @override
  String get fullScreenMode => 'Ecrã Inteiro';

  @override
  String get defaultHomeScreen => 'Ecrã Inicial Padrão';

  @override
  String get player => 'Reprodutor';

  @override
  String get defaultPlayer => 'Reprodutor Padrão';

  @override
  String get leftGesture => 'Gesto Esquerdo';

  @override
  String get rightGesture => 'Gesto Direito';

  @override
  String get doubleTapToSeek => 'Toque Duplo para Navegar';

  @override
  String get swipeToSeek => 'Deslizar para Navegar';

  @override
  String get seekDuration => 'Duração da Navegação';

  @override
  String get defaultResizeMode => 'Modo de Redimensionamento';

  @override
  String get hardwareDecoding => 'Descodificação de Hardware';

  @override
  String get network => 'Rede';

  @override
  String get dnsOverHttps => 'DNS sobre HTTPS';

  @override
  String get dohProvider => 'Fornecedor DoH';

  @override
  String get githubProxy => 'Proxy do GitHub';

  @override
  String get githubProxySubtitle =>
      'Encaminhar as transferências de extensões através do jsDelivr para contornar bloqueios do operador.';

  @override
  String get manageExtensions => 'Gerir Extensões';

  @override
  String get resetDataKeepExtensions => 'Limpar Dados (Manter Extensões)';

  @override
  String get developer => 'Programador';

  @override
  String get developerOptions => 'Opções de Programador';

  @override
  String get about => 'Sobre';

  @override
  String get version => 'Versão';

  @override
  String get openSourceLicences => 'Licenças de código aberto';

  @override
  String get openSourceLicencesSubtitle =>
      'O SkyStream é software livre sob a GNU GPL v3';

  @override
  String get appLegalese =>
      'Copyright © 2025–2026 Colaboradores do SkyStream.\nO SkyStream é software livre: pode redistribuí-lo e modificá-lo nos termos da Licença Pública Geral GNU, versão 3. É fornecido SEM QUALQUER GARANTIA. O código-fonte está em github.com/akashdh11/skystream.';

  @override
  String get enabled => 'Ativado';

  @override
  String get disabled => 'Desativado';

  @override
  String get discord => 'Discord';

  @override
  String get discordSubtitle => 'Junte-se ao nosso servidor';

  @override
  String get telegram => 'Telegram';

  @override
  String get telegramSubtitle => 'Junte-se ao nosso canal';

  @override
  String developedBy(String name) {
    return 'Desenvolvido por $name';
  }

  @override
  String get system => 'Sistema';

  @override
  String get dark => 'Escuro';

  @override
  String get light => 'Claro';

  @override
  String get later => 'Depois';

  @override
  String get updateNow => 'Atualizar Agora';

  @override
  String get save => 'Guardar';

  @override
  String get cancel => 'Cancelar';

  @override
  String get close => 'Fechar';

  @override
  String get delete => 'Apagar';

  @override
  String get viewDetails => 'Ver Detalhes';

  @override
  String get clearAll => 'Limpar Tudo';

  @override
  String get all => 'Tudo';

  @override
  String get none => 'Nenhum';

  @override
  String get confirmDownload => 'Confirmar Transferência';

  @override
  String get downloadNow => 'Transferir Agora';

  @override
  String get downloadUnavailable => 'Indisponível';

  @override
  String get selectAnotherSource => 'Selecionar Outro';

  @override
  String get watchHistoryCleared => 'Histórico de visualização limpo';

  @override
  String get downloadingUpdate => 'A transferir atualização…';

  @override
  String updateAvailableTag(String tag) {
    return 'Atualização Disponível: $tag';
  }

  @override
  String get selectProviderToStart => 'Selecione um fornecedor para começar';

  @override
  String get continueWatching => 'Continuar a Ver';

  @override
  String get noInternetConnection => 'Sem Ligação à Internet';

  @override
  String get goToDownloads => 'Ir para Transferências';

  @override
  String get selectProvider => 'Selecionar Fornecedor';

  @override
  String get searchHint => 'Procurar filmes, séries…';

  @override
  String get recentSearches => 'Pesquisas recentes';

  @override
  String removeFromSearchHistory(String query) {
    return 'Remover $query do histórico de pesquisa';
  }

  @override
  String get noResultsFound => 'Nenhum resultado encontrado.';

  @override
  String get popularMovies => 'Filmes Populares';

  @override
  String get popularTVShows => 'Séries Populares';

  @override
  String get newMovies => 'Novos Filmes';

  @override
  String get newTVShows => 'Novas Séries';

  @override
  String get featuredMovies => 'Filmes em Destaque';

  @override
  String get featuredTVShows => 'Séries em Destaque';

  @override
  String get downloads => 'Transferências';

  @override
  String get bookmarks => 'Favoritos';

  @override
  String get noDownloadsYet => 'Sem transferências';

  @override
  String get deleteAll => 'Apagar Tudo';

  @override
  String get completed => 'Concluído';

  @override
  String get statusFinished => 'Concluído';

  @override
  String get statusFailed => 'Falhou';

  @override
  String get statusCanceled => 'Cancelado';

  @override
  String get statusPaused => 'Pausado';

  @override
  String get language => 'Idioma';

  @override
  String get english => 'Inglês';

  @override
  String get hindi => 'Hindi';

  @override
  String get kannada => 'Canarês';

  @override
  String get unknown => 'Desconhecido';

  @override
  String get on => 'Ligado';

  @override
  String get off => 'Desligado';

  @override
  String get resetDataSubtitle =>
      'Limpar definições, favoritos e histórico, manter extensões';

  @override
  String get factoryResetSubtitle =>
      'Apagar todos os dados, definições e extensões';

  @override
  String get developerOptionsSubtitle =>
      'Ferramentas de depuração e reprodução local';

  @override
  String get loading => 'A carregar…';

  @override
  String get sec => 'seg';

  @override
  String get min => 'min';

  @override
  String playerRewindSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Recuar $count segundos',
      one: 'Recuar $count segundo',
    );
    return '$_temp0';
  }

  @override
  String playerForwardSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Avançar $count segundos',
      one: 'Avançar $count segundo',
    );
    return '$_temp0';
  }

  @override
  String get builtInPlayer => 'Reprodutor integrado';

  @override
  String get customNotSet => 'Personalizado (não definido)';

  @override
  String get left => 'Esquerdo';

  @override
  String get right => 'Direito';

  @override
  String size(int size) {
    return 'Tamanho: $size';
  }

  @override
  String get background => 'Fundo';

  @override
  String get customDohUrlLabel => 'URL DoH Personalizado';

  @override
  String get enterCustomDohUrl => 'Introduza o seu URL DoH';

  @override
  String get resetDataDialogTitle => 'Repor Dados?';

  @override
  String get resetDataDialogContent =>
      'As definições, os favoritos e o histórico serão limpos. As extensões instaladas NÃO serão apagadas.';

  @override
  String get factoryResetDialogTitle => 'Repor Tudo?';

  @override
  String get factoryResetDialogContent =>
      'Isto apagará TUDO: favoritos, histórico, definições e TODAS as extensões. Não é possível anular.';

  @override
  String get synopsis => 'Sinopse';

  @override
  String get noDescription => 'Sem descrição disponível.';

  @override
  String get videoAlreadyDownloadedPrompt =>
      'Este vídeo já foi transferido. O que deseja fazer?';

  @override
  String get playNow => 'Reproduzir Agora';

  @override
  String get upNext => 'A seguir';

  @override
  String get no => 'Não';

  @override
  String get downloadPaused => 'Transferência Pausada';

  @override
  String get downloading => 'A transferir';

  @override
  String get speed => 'Velocidade';

  @override
  String get remaining => 'Restante';

  @override
  String get resume => 'Retomar';

  @override
  String get pause => 'Pausa';

  @override
  String get subtitles => 'Legendas';

  @override
  String get options => 'Opções';

  @override
  String get noSubtitlesFound => 'Nenhuma legenda encontrada';

  @override
  String get playbackSpeed => 'Velocidade de Reprodução';

  @override
  String get resetDelay => 'Repor Atraso';

  @override
  String get resetToDefault => 'Repor Padrão';

  @override
  String get fontSize => 'Tamanho da Fonte';

  @override
  String get textColor => 'Cor do Texto';

  @override
  String get backgroundColor => 'Cor de Fundo';

  @override
  String get searchSubtitleNameHint => 'Nome da legenda…';

  @override
  String removeRepoConfirm(String repoName) {
    return 'Remover $repoName?';
  }

  @override
  String get addRepository => 'Adicionar Repositório';

  @override
  String get installed => 'Instalada';

  @override
  String get repositories => 'Repositórios';

  @override
  String get install => 'Instalar';

  @override
  String installFromThisRepositoryTitle(String pluginName) {
    return 'Instalar $pluginName deste repositório?';
  }

  @override
  String installFromThisRepositoryMessage(
    String source,
    String version,
    String repoName,
  ) {
    return 'A cópia que tem veio de $source. A versão $version de $repoName ficará no lugar dela e, a partir daí, as atualizações virão só de $repoName.';
  }

  @override
  String get error => 'Erro';

  @override
  String get ok => 'OK';

  @override
  String get movies => 'Filmes';

  @override
  String get series => 'Séries';

  @override
  String get anime => 'Anime';

  @override
  String get liveStreams => 'TV em direto';

  @override
  String get debug => 'DEPURAÇÃO';

  @override
  String get startOver => 'Recomeçar';

  @override
  String get goBack => 'Voltar';

  @override
  String get restartApp => 'Reiniciar a aplicação';

  @override
  String get resolving => 'A resolver…';

  @override
  String get downloaded => 'Transferido';

  @override
  String get download => 'Transferir';

  @override
  String get streamUrl => 'URL de Stream';

  @override
  String get play => 'Reproduzir';

  @override
  String pausedAt(String time) {
    return 'Pausado em $time';
  }

  @override
  String get confirmClearHistory => 'Limpar todo o histórico?';

  @override
  String seasonWithNumber(Object number) {
    return 'Temporada $number';
  }

  @override
  String get starting => 'A iniciar…';

  @override
  String percentWatched(int percent) {
    return '$percent% visto';
  }

  @override
  String get sub => 'Leg';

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
  String get debugTools => 'Ferramentas de Depuração';

  @override
  String get playLocalVideo => 'Vídeo Local';

  @override
  String get playLocalVideoSubtitle => 'Reproduzir do dispositivo';

  @override
  String get streamUrlSubtitle => 'Reproduzir de URL';

  @override
  String get streamTorrent => 'Stream Torrent';

  @override
  String get streamTorrentSubtitle => 'Selecionar ficheiro torrent';

  @override
  String get enterVideoUrlHint => 'URL do Vídeo';

  @override
  String get networkStream => 'Stream de Rede';

  @override
  String removedFromHistory(String title) {
    return 'Removido: $title';
  }

  @override
  String get custom => 'Personalizado';

  @override
  String get removeFromHistory => 'Remover do Histórico';

  @override
  String get live => 'DIRETO';

  @override
  String get volume => 'Volume';

  @override
  String get decrease => 'Diminuir';

  @override
  String get increase => 'Aumentar';

  @override
  String get brightness => 'Brilho';

  @override
  String get fit => 'Ajustar';

  @override
  String get zoom => 'Zoom';

  @override
  String get stretch => 'Esticar';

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
    return 'Fonte para $playerName';
  }

  @override
  String get goToExtensions => 'Ir para extensões';

  @override
  String get availableSources => 'Fontes Disponíveis';

  @override
  String get seasons => 'Temporadas';

  @override
  String get episodes => 'Episódios';

  @override
  String get selectSourceToPlay =>
      'Escolha uma fonte em “Fontes Disponíveis” para reproduzir.';

  @override
  String episodeCountOnly(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString Episódios',
      one: '$countString Episódio',
    );
    return '$_temp0';
  }

  @override
  String get noEpisodesFound => 'Sem episódios encontrados';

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
  String get sources => 'Fontes';

  @override
  String get tracks => 'Faixas';

  @override
  String get content => 'Conteúdo';

  @override
  String get stats => 'Estatísticas';

  @override
  String get resize => 'Tamanho';

  @override
  String get next => 'Seguinte';

  @override
  String get previous => 'Anterior';

  @override
  String get pip => 'PiP';

  @override
  String get rotate => 'Rodar';

  @override
  String get windowed => 'Janela';

  @override
  String get fullscreen => 'Ecrã Inteiro';

  @override
  String get movieDetails => 'Detalhes';

  @override
  String get showDetails => 'Detalhes da série';

  @override
  String get tagline => 'Slogan';

  @override
  String get status => 'Estado';

  @override
  String get releaseDate => 'Data de Lançamento';

  @override
  String get firstAirDate => 'Primeira Emissão';

  @override
  String get originalLanguage => 'Idioma Original';

  @override
  String get originCountry => 'País de Origem';

  @override
  String get budgetLabel => 'Orçamento';

  @override
  String get revenueLabel => 'Receita';

  @override
  String get paused => 'Pausado';

  @override
  String get watched => 'Visto';

  @override
  String get watching => 'A Ver';

  @override
  String get lastWatched => 'Última Vez';

  @override
  String get movie => 'Filme';

  @override
  String get director => 'Realizador';

  @override
  String get creator => 'Criador';

  @override
  String get showMore => 'Ler mais';

  @override
  String get showLess => 'Menos';

  @override
  String get viewAll => 'Ver Tudo';

  @override
  String get serverError => 'Erro de servidor.';

  @override
  String get generalError => 'Ocorreu um erro.';

  @override
  String get skip => 'Saltar';

  @override
  String get skipIntro => 'Saltar introdução';

  @override
  String get skipOutro => 'Saltar créditos';

  @override
  String get skipRecap => 'Saltar resumo';

  @override
  String get goLive => 'Em Direto';

  @override
  String get dismiss => 'Fechar';

  @override
  String get trying => 'A tentar';

  @override
  String get failed => 'Falhou';

  @override
  String get selected => 'Selecionado';

  @override
  String get playing => 'A reproduzir';

  @override
  String get pending => 'Pendente';

  @override
  String get openSubtitles => 'OpenSubtitles';

  @override
  String get subDl => 'SubDL';

  @override
  String get subSource => 'SubSource';

  @override
  String get unmeteredQualityPreference =>
      'Preferência de qualidade em Wi-Fi ou cabo';

  @override
  String get mobileQualityPreference => 'Preferência de qualidade móvel';

  @override
  String get anyNoPreference => 'Qualquer (sem preferência)';

  @override
  String get accounts => 'Contas';

  @override
  String get connectionFailed => 'Falha na conexão';

  @override
  String get username => 'Nome de usuário';

  @override
  String get password => 'Palavra-passe';

  @override
  String get apiKey => 'Chave API';

  @override
  String get email => 'E-mail';

  @override
  String get openSubtitlesAuthSubtitle =>
      'Insira suas credenciais para limites maiores e legendas sem anúncios.';

  @override
  String get subDlAuthSubtitle =>
      'Insira sua chave API do SubDL diretamente ou obtenha-a usando suas credenciais.';

  @override
  String get subSourceAuthSubtitle =>
      'O SubSource funciona por padrão, mas você pode adicionar uma chave API oficial para maior confiabilidade.';

  @override
  String get qualityNotGuaranteed =>
      'A qualidade não é garantida. As fontes são ordenadas por esta preferência, e as que têm várias qualidades são reproduzidas nela ou na mais próxima abaixo. Tudo depende do que o fornecedor oferece.';

  @override
  String get keepSourcesOriginalOrder => 'Manter ordem original das fontes';

  @override
  String get openLink => 'Abrir link';

  @override
  String get diagnostics => 'Diagnóstico';

  @override
  String get viewLogs => 'Ver registos';

  @override
  String get viewLogsSubtitle => 'Ver atividade e erros da aplicação';

  @override
  String get clearCache => 'Limpar a cache de imagens e vídeos';

  @override
  String get clearCacheSubtitle =>
      'Liberta o espaço ocupado por imagens e vídeos em cache';

  @override
  String get clearCacheDialogTitle => 'Limpar a cache?';

  @override
  String get clearCacheDialogContent =>
      'As imagens e os vídeos em cache serão apagados. As transferências, as definições, o histórico e as extensões ficam.';

  @override
  String get clearCacheNow => 'Limpar cache';

  @override
  String get cacheCleared => 'Cache limpa';

  @override
  String get calculating => 'A calcular…';

  @override
  String get playerControls => 'Controlos do reprodutor';

  @override
  String get playerControlsSubtitle =>
      'Mostrar ou ocultar os botões do reprodutor';

  @override
  String get showPip => 'Botão de ecrã no ecrã';

  @override
  String get showResize => 'Botão de tamanho';

  @override
  String get showRotate => 'Botão de rodar';

  @override
  String get showPlaybackSpeed => 'Botão de velocidade de reprodução';

  @override
  String get showVolume => 'Botão de volume';

  @override
  String get showEpisodeNavigation => 'Botões de episódio anterior e seguinte';

  @override
  String get playerNothingToPlay => 'Nada para reproduzir.';

  @override
  String playerCouldNotLoadSources(String error) {
    return 'Não foi possível carregar as fontes: $error';
  }

  @override
  String get playerResolutionCancelled => 'Cancelado.';

  @override
  String get playerNoStreamsFound => 'Nenhuma fonte encontrada.';

  @override
  String get playerDrmWidevine =>
      'Esta fonte usa o DRM Widevine, que exige um módulo de licença que este reprodutor não tem.';

  @override
  String get playerDrmPlayReady =>
      'Esta fonte usa o DRM PlayReady, que exige um módulo de licença que este reprodutor não tem.';

  @override
  String get playerDrmLicenceServer =>
      'Esta fonte precisa de uma chave de desencriptação de um servidor de licenças, e o servidor não enviou nenhuma válida.';

  @override
  String get playerDrmUnknown =>
      'Esta fonte está encriptada e não foi recebida nenhuma chave de desencriptação válida.';

  @override
  String playerPlaybackFailed(String error) {
    return 'Falha na reprodução: $error';
  }

  @override
  String playerNoSourcesPlayable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Não foi possível reproduzir nenhuma das $count fontes.',
      one: 'Não foi possível reproduzir a única fonte.',
    );
    return '$_temp0';
  }

  @override
  String playerNoSourcesPlayableWithReason(int count, String reason) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Não foi possível reproduzir nenhuma das $count fontes: $reason',
      one: 'Não foi possível reproduzir a única fonte: $reason',
    );
    return '$_temp0';
  }

  @override
  String get playerPreparingTorrent => 'A preparar o torrent…';

  @override
  String playerTorrentPeers(
    int connected,
    int total,
    String speed,
    String loaded,
  ) {
    return '$connected/$total pares · $speed · $loaded transferidos';
  }

  @override
  String get playerReasonTorrentNotPrepared =>
      'não foi possível preparar o torrent';

  @override
  String get playerReasonNoPlayableAddress =>
      'a fonte não tem um endereço válido';

  @override
  String get playerReasonLiveFeedDropped =>
      'a emissão em direto caiu várias vezes';

  @override
  String get playerReasonStreamEndedEarly => 'o vídeo terminou cedo demais';

  @override
  String get playerReasonPlaybackError => 'erro de reprodução';

  @override
  String get playerReasonSourceStoppedResponding =>
      'a fonte deixou de responder';

  @override
  String get playerReasonSourceNeverStarted => 'a fonte não chegou a começar';

  @override
  String get playerReasonNetworkDropped => 'a rede caiu';

  @override
  String get playerSourceReachable => 'Acessível';

  @override
  String get playerReasonStreamEndedBeforePlaying =>
      'o vídeo terminou antes de começar';

  @override
  String playerFinished(String title) {
    return 'Terminou “$title”';
  }

  @override
  String get playerReconnecting => 'A religar…';

  @override
  String get playerWaitingForNetwork => 'À espera da rede…';

  @override
  String get torrentStats => 'Estatísticas do torrent';

  @override
  String get original => 'Original';

  @override
  String playerTrackNumber(int id) {
    return 'Faixa $id';
  }

  @override
  String get subtitleDelay => 'Atraso das legendas';

  @override
  String get playerSourceRestoredPrevious =>
      'Não foi possível reproduzir essa fonte. A anterior foi reposta.';

  @override
  String get playerTorrentFileNotReady =>
      'Esse ficheiro ainda não está pronto para reproduzir.';

  @override
  String get torrentFiles => 'Ficheiros do torrent';

  @override
  String get audio => 'Áudio';

  @override
  String get noAudioTracksReported => 'Nenhuma faixa de áudio detetada';

  @override
  String get loadSubtitleFile => 'Carregar ficheiro de legendas';

  @override
  String get searchSubtitlesOnline => 'Procurar online';

  @override
  String get subtitleLanguage => 'Idioma das legendas';

  @override
  String subtitleSearchFailed(String error) {
    return 'A pesquisa falhou: $error';
  }

  @override
  String get subtitleSearchPrompt =>
      'Procure um título para encontrar legendas para ele.';

  @override
  String get noSubtitlesFoundTryAnother =>
      'Nenhuma legenda encontrada. Experimente outro título ou idioma, ou verifique a ligação.';

  @override
  String get seedsPeers => 'Sementes / Pares';

  @override
  String get subtitleAppearanceNote =>
      'As alterações veem-se de imediato. Durante um vídeo, também pode fazê-las em Estilo das legendas, no separador Legendas do reprodutor.';

  @override
  String get textSize => 'Tamanho do texto';

  @override
  String get subtitleTextColour => 'Cor do texto';

  @override
  String get resetSubtitleAppearance => 'Repor o aspeto das legendas';

  @override
  String get resetSubtitleAppearanceSubtitle =>
      'Volta ao texto branco no tamanho 22';

  @override
  String get subtitlePreviewSample =>
      'O avô já põe à irmã Ângela três cafés e açaí';

  @override
  String get colorWhite => 'Branco';

  @override
  String get colorYellow => 'Amarelo';

  @override
  String get colorCyan => 'Ciano';

  @override
  String get colorGreen => 'Verde';

  @override
  String get colorMagenta => 'Magenta';

  @override
  String get colorRed => 'Vermelho';

  @override
  String get colorBlack => 'Preto';

  @override
  String get colorDarkGrey => 'Cinzento-escuro';

  @override
  String get subtitleStyle => 'Estilo das legendas';

  @override
  String get subtitleBackgroundOpacity => 'Opacidade do fundo';

  @override
  String get subtitleOutline => 'Contorno';

  @override
  String get subtitleOutlineNone => 'Nenhum';

  @override
  String get subtitleOutlineThin => 'Fino';

  @override
  String get subtitleOutlineNormal => 'Normal';

  @override
  String get subtitleOutlineThick => 'Grosso';

  @override
  String get subtitlePosition => 'Posição';

  @override
  String get subtitlePositionBottom => 'Em baixo';

  @override
  String subtitlePositionRaised(int percent) {
    return '+$percent%';
  }

  @override
  String get subtitleBold => 'Negrito';

  @override
  String get subtitleFont => 'Tipo de letra';

  @override
  String get subtitleFontDefault => 'Padrão';

  @override
  String get subtitleFontSerif => 'Com serifa';

  @override
  String get subtitleFontMonospace => 'Monoespaçado';

  @override
  String get subtitleTextOpacity => 'Opacidade do texto';

  @override
  String subtitlePercent(int percent) {
    return '$percent%';
  }

  @override
  String get subtitleEncoding => 'Codificação';

  @override
  String get subtitleEncodingAuto => 'Automática';

  @override
  String get subtitleEncodingCentralEuropean => 'Centro-europeia';

  @override
  String get subtitleEncodingCyrillic => 'Cirílica';

  @override
  String get subtitleEncodingWestern => 'Ocidental';

  @override
  String get subtitleEncodingGreek => 'Grega';

  @override
  String get subtitleEncodingTurkish => 'Turca';

  @override
  String get subtitleEncodingHebrew => 'Hebraica';

  @override
  String get subtitleEncodingArabic => 'Árabe';

  @override
  String get subtitleEncodingBaltic => 'Báltica';

  @override
  String get subtitleEncodingVietnamese => 'Vietnamita';

  @override
  String get stepperDecrease => 'Diminuir';

  @override
  String get stepperIncrease => 'Aumentar';

  @override
  String get playerNowPlaying => 'Em reprodução';

  @override
  String get playerQualityFilterDropped =>
      'Nada corresponde à sua preferência de qualidade, por isso são mostradas todas as fontes.';

  @override
  String playerSeeders(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sementes',
      one: '$count semente',
      zero: '$count sementes',
    );
    return '$_temp0';
  }

  @override
  String get playerFiles => 'Ficheiros';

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
  String get audioDelay => 'Atraso do áudio';

  @override
  String get subtitleSearchTitleFallback =>
      'Nada foi encontrado pelo ID deste título. São mostrados resultados pelo nome.';

  @override
  String get subtitleSearchSeasonFallback =>
      'Não há legendas para este episódio. Estas são da temporada inteira, por isso confirme o número do episódio no nome do ficheiro.';

  @override
  String get sourcesSearching => 'A pesquisar nos scrapers…';

  @override
  String get sourcesEmptyFiltered =>
      'Nenhuma fonte corresponde aos filtros atuais.';

  @override
  String get sourcesEmptyAllFailed =>
      'Todos os scrapers falharam. Verifique a ligação ou atualize os scrapers.';

  @override
  String sourcesEmptySomeFailed(int failed, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      failed,
      locale: localeName,
      other: '$failed de $total scrapers falharam.',
      one: '$failed de $total scrapers falhou.',
      zero: '$failed de $total scrapers falharam.',
    );
    return 'Nenhuma fonte encontrada. $_temp0';
  }

  @override
  String get sourcesEmptyNothingFound =>
      'Nenhum dos seus scrapers tem este título.';

  @override
  String get subtitleDefault => 'Legendas por padrão';

  @override
  String get subtitleDefaultAuto => 'Automático';

  @override
  String get subtitleDefaultAutoDetail =>
      'O vídeo começa com a legenda que a fonte seleciona, de preferência no seu idioma de legendas, se houver.';

  @override
  String get subtitleDefaultOffDetail =>
      'O vídeo começa sem legendas. Pode ativá-las no menu Legendas do reprodutor.';

  @override
  String get audioLanguage => 'Idioma do áudio';

  @override
  String get audioLanguageAuto => 'Automático';

  @override
  String get audioLanguageAutoDetail =>
      'O vídeo começa com o áudio que a fonte seleciona.';

  @override
  String get networkBuffer => 'Buffer de rede';

  @override
  String playerGettingLinks(String plugin) {
    return 'A obter fontes de $plugin…';
  }

  @override
  String get playerSourceChecking => 'A verificar…';

  @override
  String get playerSourceOpening => 'A abrir…';

  @override
  String get playerSourceNotChecked => 'Não verificada';

  @override
  String get playerReasonNoAnswer => 'o link não respondeu';

  @override
  String get playerSourceUnplayable => 'Não reproduz';

  @override
  String get playerSourceCannotSeek => 'Só desde o início';

  @override
  String get playerSourceNotVideo => 'Não é um vídeo';

  @override
  String get nuvioPlugins => 'Plugins do Nuvio';

  @override
  String get stremioAddons => 'Complementos Stremio';

  @override
  String get addonSourcesSearchTooltip => 'Procurar nas fontes';

  @override
  String get addonSourcesCloseSearchTooltip => 'Fechar pesquisa';

  @override
  String get addonSourcesSearchHint => 'Complemento, fornecedor, qualidade…';

  @override
  String get cloudStream => 'CloudStream';

  @override
  String get searchTagSkyStream => 'SkyStream';

  @override
  String get searchTagStremio => 'Stremio';

  @override
  String get searchTagNuvio => 'Nuvio';

  @override
  String get cloudStreamExtensions => 'Extensões do CloudStream';

  @override
  String get cloudStreamExtensionsSubtitle =>
      'Instalar e gerir extensões do CloudStream (.cs3)';

  @override
  String get cloudStreamOn =>
      'Os fornecedores das extensões instaladas aparecem em Início, na pesquisa e na lista de fornecedores.';

  @override
  String get cloudStreamOff =>
      'Desativado: nenhuma extensão do CloudStream é carregada e os fornecedores delas não aparecem em lado nenhum. Nada é desinstalado.';

  @override
  String cloudStreamUpdatesAvailable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count atualizações disponíveis',
      one: '$count atualização disponível',
      zero: '$count atualizações disponíveis',
    );
    return '$_temp0';
  }

  @override
  String get cloudStreamRemove => 'Remover';

  @override
  String cloudStreamProviders(String names) {
    return 'Fornecedores: $names';
  }

  @override
  String get cloudStreamUpdate => 'Atualizar';

  @override
  String cloudStreamUninstalled(String name) {
    return 'Removido: $name';
  }

  @override
  String get clearanceVerify => 'Verificar';

  @override
  String checksCheckingAll(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'A verificar $count sites automaticamente…',
      one: 'A verificar $count site automaticamente…',
      zero: 'A verificar $count sites automaticamente…',
    );
    return '$_temp0';
  }

  @override
  String checksNeedYou(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sites precisam de si',
      one: '$count site precisa de si',
      zero: '$count sites precisam de si',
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
      zero: '$count verificados',
    );
    return '$_temp0';
  }

  @override
  String checksChecking(int count) {
    return '$count em verificação';
  }

  @override
  String checksFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count não puderam ser verificados',
      one: '$count não pôde ser verificado',
      zero: '$count não puderam ser verificados',
    );
    return '$_temp0';
  }

  @override
  String checksOpening(String site) {
    return 'A abrir a verificação de $site…';
  }

  @override
  String get checksVerifyAll => 'Verificar todos';

  @override
  String get checksShow => 'Mostrar os sites';

  @override
  String get checksHide => 'Ocultar os sites';

  @override
  String get checkStateNeedsYou => 'Precisa de uma verificação rápida sua';

  @override
  String get checkStateCleared => 'Verificado';

  @override
  String get checkStateSearchingAgain => 'Verificado · a procurar de novo…';

  @override
  String get checkStateUnreachable => 'Não foi possível aceder ao site';

  @override
  String get checkStateBlocked => 'Bloqueado pelo site; experimente sem VPN';

  @override
  String checkStateSentElsewhere(String host) {
    return 'O site leva o navegador para $host; a extensão pode precisar de ser atualizada';
  }

  @override
  String get checkStateStillNotCleared => 'Verificação ainda pendente';

  @override
  String get checkStateOutdated =>
      'Atualize o Android System WebView para passar na verificação deste site';

  @override
  String get checkStateTooOld =>
      'O navegador deste dispositivo é demasiado antigo para a verificação deste site';

  @override
  String get checkStateIneffective =>
      'A verificação foi aceite, mas este site continua a recusar o SkyStream. Tente novamente dentro de alguns minutos.';

  @override
  String get checkStateKeepsAsking =>
      'Este site está sempre a pedir a verificação. Tente mais tarde ou sem VPN.';

  @override
  String get checkUpdateWebView => 'Atualizar';

  @override
  String get checkAskAgain => 'Perguntar de novo';

  @override
  String get checkQuietNote => 'Não abre automaticamente';

  @override
  String checkMovedFrom(String site) {
    return 'antes era $site';
  }

  @override
  String get checkCloudStreamExtension => 'Uma extensão do CloudStream';

  @override
  String checkLineChecking(String site, int seconds) {
    return 'A verificar $site automaticamente… $seconds s';
  }

  @override
  String checkLineNeedsYou(String site) {
    return '$site precisa de uma verificação rápida';
  }

  @override
  String get extensionSheetCantShow =>
      'Esta parte ainda não pode ser mostrada no SkyStream.';

  @override
  String get extensionSheetClose => 'Fechar';

  @override
  String get extensionSheetForceClose => 'Forçar fecho';

  @override
  String get extensionSheetMore => 'Mais';

  @override
  String extensionSheetError(String error) {
    return 'A extensão não aceitou isto: $error';
  }

  @override
  String get extensionSheetFieldHint => 'Escreva aqui';

  @override
  String get extensionCopied => 'Copiado';

  @override
  String get extensionOpenLink => 'Abrir link';

  @override
  String get swipeAgainToBoost =>
      'Deslize para cima de novo para passar dos 100%';

  @override
  String get showStatusOngoing => 'Em exibição';

  @override
  String get showStatusCompleted => 'Terminado';

  @override
  String get comingSoon => 'Brevemente';

  @override
  String episodeAirsOn(String date) {
    return 'Estreia a $date';
  }

  @override
  String seasonNumberAndName(Object number, String name) {
    return 'Temporada $number: $name';
  }

  @override
  String castLine(String names) {
    return 'Elenco: $names';
  }

  @override
  String get actorRoleMain => 'Principal';

  @override
  String get actorRoleSupporting => 'Secundário';

  @override
  String get actorRoleBackground => 'Figurante';

  @override
  String get playerQuality => 'Qualidade';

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
      'Dimensionado para cada vídeo segundo a sua taxa de bits e a memória deste dispositivo.';

  @override
  String get devQoeLog => 'Registo de QoE';

  @override
  String get devQoeLogSubtitle =>
      'Escreve os tempos de reprodução no registo da aplicação';

  @override
  String get playerGoLive => 'Ir para o direto';

  @override
  String playerBehindLive(String time) {
    return '$time atrás do direto';
  }

  @override
  String devDisplayReadout(int width, int height, String ratio) {
    return 'Ecrã: $width × $height dp a $ratio×';
  }

  @override
  String get windowMinimize => 'Minimizar';

  @override
  String get windowMaximize => 'Maximizar';

  @override
  String get windowRestore => 'Restaurar';

  @override
  String get windowStayOnTop => 'Sempre visível';

  @override
  String get menuWindow => 'Janela';

  @override
  String get menuStayOnTop => 'Sempre Visível';

  @override
  String get menuDisableStayOnTop => 'Desativar Sempre Visível';

  @override
  String get migrationTitle => 'A atualizar a sua biblioteca';

  @override
  String get migrationBody =>
      'Isto acontece uma vez depois de uma atualização. O histórico, os favoritos, as transferências e as definições continuam consigo.';

  @override
  String migrationProgress(int step, int steps) {
    return 'Passo $step de $steps';
  }

  @override
  String get migrationStalled =>
      'A atualização da sua biblioteca não terminou nas duas últimas vezes.';

  @override
  String get storageNewerTitle =>
      'Esta biblioteca é de uma versão mais recente do SkyStream';

  @override
  String get storageNewerBody =>
      'Instale a versão mais recente do SkyStream para a abrir. Nada foi alterado neste dispositivo.';

  @override
  String get safeStartNotice =>
      'O SkyStream arrancou sem extensões depois de dois arranques falhados.';

  @override
  String get extensionsOffThisLaunch =>
      'As extensões estão desativadas desta vez, porque a aplicação não arrancou bem. Voltam a carregar da próxima vez.';

  @override
  String get checkForUpdates => 'Procurar atualizações';

  @override
  String get addAddon => 'Adicionar complemento';

  @override
  String get switchOn => 'Ativar';

  @override
  String get switchOff => 'Desativar';

  @override
  String get catalogLastCheckFailed =>
      'A última verificação de atualizações falhou';

  @override
  String get catalogErrorNotARepository =>
      'Esse endereço não é de um repositório';

  @override
  String get catalogErrorUnreachable => 'Não foi possível aceder';

  @override
  String get catalogErrorNeedsPerson =>
      'O site pede uma verificação: abra-o para a concluir';

  @override
  String get catalogErrorTooLarge => 'Demasiado grande para carregar';

  @override
  String get catalogErrorBadArchive => 'A transferência não é um plugin válido';

  @override
  String get catalogErrorIncompatible =>
      'Não funciona com esta versão da aplicação';

  @override
  String get catalogErrorAlreadyAdded => 'Já foi adicionado';

  @override
  String get catalogErrorSystemOff => 'Ative primeiro o CloudStream';

  @override
  String get catalogErrorNotListed => 'Já não está na lista do repositório';

  @override
  String get catalogErrorNameClash =>
      'Dois dos scrapers têm o mesmo nome de ficheiro';

  @override
  String get catalogErrorUnexpected => 'Algo correu mal';

  @override
  String get repositoryGeneric => 'Repositório';

  @override
  String get addonGeneric => 'Complemento';

  @override
  String extensionsNewRepositoriesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count novos repositórios',
      one: '$count novo repositório',
      zero: '$count novos repositórios',
    );
    return '$_temp0';
  }

  @override
  String get searchNoExtensions => 'Adicione extensões para procurar nelas';

  @override
  String get searchSectionLoadFailed => 'Não foi possível carregar';

  @override
  String get extensionFailedTimeout => 'Demorou demasiado a responder';

  @override
  String get extensionFailedCheck => 'O site pede uma verificação';

  @override
  String get extensionFailedOffline => 'Não foi possível ligar';

  @override
  String get extensionCutShort => 'Parou antes de responder';

  @override
  String get titleMissing =>
      'A extensão deste título não está instalada ou está desativada';

  @override
  String get titleExtensionFailed => 'A extensão deste título não carregou';

  @override
  String get titleWaiting => 'À espera que a extensão deste título carregue';

  @override
  String get titleNotDescribed =>
      'Nenhum complemento conseguiu descrever este título';

  @override
  String get noStreamsFound => 'Nenhuma fonte encontrada';

  @override
  String get checkingDebrid => 'A consultar o debrid…';

  @override
  String get titleNeedsTmdbKey => 'Este título precisa de uma chave do TMDB';

  @override
  String get titleTmdbKeyRefused => 'O TMDB recusou a chave';

  @override
  String get titleNoDetails => 'Não há detalhes deste título';

  @override
  String get titleNotLinked =>
      'Este anime não está associado ao TMDB, por isso não é possível encontrar fontes';

  @override
  String get gridEmpty => 'Nada para mostrar aqui';

  @override
  String get gridLoadFailed => 'Não foi possível carregar esta lista';

  @override
  String get gridMoreFailed => 'Não foi possível carregar mais';

  @override
  String get gridUnavailable => 'Esta lista não está disponível';

  @override
  String get chooseProvider => 'Escolher fornecedor';

  @override
  String get homeFirstRunTitle => 'Adicione um fornecedor para começar a ver';

  @override
  String get homeFirstRunBody =>
      'O SkyStream não inclui quaisquer conteúdos. Eles vêm dos fornecedores, nos repositórios que adicionar.';

  @override
  String get homeStepAddRepository => 'Adicione um repositório';

  @override
  String get homeStepInstallProvider => 'Instale um fornecedor';

  @override
  String get homeSelectBody =>
      'Escolha um fornecedor para preencher o Início ou instale um em Extensões.';

  @override
  String get homeNothingTitle => 'Nada no Início';

  @override
  String get homeNothingBody =>
      'Nenhum fornecedor aparece aqui. Escolha um ou encontre algo em Explorar.';

  @override
  String get exploreTitles => 'Explorar títulos';

  @override
  String homeUnavailableTitle(String provider) {
    return '$provider não está disponível';
  }

  @override
  String get homeUnavailableBody =>
      'Pode ter sido removido ou desativado, ou não ter carregado. Continua escolhido para o Início.';

  @override
  String homeLoadFailedTitle(String provider) {
    return 'Não foi possível carregar $provider';
  }

  @override
  String get youreOffline => 'Está sem ligação';

  @override
  String get wifiSignInTitle => 'Esta rede Wi-Fi pede início de sessão';

  @override
  String get wifiSignInBody => 'Nada é carregado enquanto não iniciar sessão.';

  @override
  String get wifiSignInOpen => 'Aceder ao Wi-Fi';

  @override
  String get wifiSignInNotOpened =>
      'Não foi possível abrir a página de início de sessão. Abra as definições de Wi-Fi do dispositivo.';

  @override
  String homeProviderEmpty(String provider) {
    return '$provider não tem nada para mostrar';
  }

  @override
  String get homeOfflineSaved => 'Sem ligação · títulos da última vez';

  @override
  String get homeUpdateFailedSaved =>
      'Falha ao atualizar · títulos da última vez';

  @override
  String get homeOneProviderAtATime =>
      'O Início mostra um fornecedor de cada vez';

  @override
  String get homeShowNothing => 'Não mostrar nada no Início';

  @override
  String get searchProviders => 'Procurar fornecedores';

  @override
  String get addToBookmarks => 'Adicionar aos favoritos';

  @override
  String get removeFromBookmarks => 'Remover dos favoritos';

  @override
  String get bookmarkAddFailed => 'Não foi possível adicionar aos favoritos';

  @override
  String get moreOptions => 'Mais opções';

  @override
  String get keyHintEnter => 'Enter';

  @override
  String get keyHintDelete => 'Del';

  @override
  String homeSlidePosition(int number, int count) {
    return '$number de $count';
  }

  @override
  String get homePauseSlideshow => 'Pausar apresentação';

  @override
  String get homePlaySlideshow => 'Retomar apresentação';

  @override
  String get homeMoreInfo => 'Mais informações';

  @override
  String get viewDetailsAction => 'Ver detalhes';

  @override
  String get clearWatchHistoryTitle => 'Limpar o histórico de visualização?';

  @override
  String get clearWatchHistoryBody =>
      'Isto remove do Histórico e de Continuar a Ver tudo o que viu. Os favoritos e as transferências ficam.';

  @override
  String homeMinutesLeft(int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: 'Faltam $minutes min',
      one: 'Falta $minutes min',
      zero: 'Faltam $minutes min',
    );
    return '$_temp0';
  }

  @override
  String get homeLiveChannel => 'Canal em direto';

  @override
  String get removeFromHistoryAction => 'Remover do histórico';

  @override
  String get removeFromTraktAction => 'Remover do Trakt';

  @override
  String get syncedFromTrakt => 'Sincronizado do Trakt';

  @override
  String removeFromTraktTitle(String title) {
    return 'Remover “$title” do Trakt?';
  }

  @override
  String get removeFromTraktBody =>
      'Isto remove o progresso deste título da sua conta do Trakt, em todos os dispositivos sincronizados com ela. O histórico deste dispositivo fica.';

  @override
  String get syncedRemoveFailed => 'Não foi possível remover do Trakt';

  @override
  String searchResultsFor(String query) {
    return 'Resultados para “$query”';
  }

  @override
  String get searchScopeAll => 'Todos os fornecedores';

  @override
  String searchOnlyProvider(String provider) {
    return 'Só $provider';
  }

  @override
  String get searchClearQuery => 'Limpar pesquisa';

  @override
  String get searchChipPending => '…';

  @override
  String get searchChipNone => '· nada';

  @override
  String get searchChipFailed => 'falhou';

  @override
  String get searchChipFailedRetry => 'falhou · Repetir';

  @override
  String searchChipCutShortRetry(int count) {
    return '$count · Repetir';
  }

  @override
  String searchChipLabelResults(String provider, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count resultados',
      one: '$count resultado',
      zero: '$count resultados',
    );
    return '$provider, $_temp0';
  }

  @override
  String searchChipLabelSearching(String provider) {
    return '$provider, a procurar';
  }

  @override
  String searchChipLabelNone(String provider) {
    return '$provider, nada encontrado';
  }

  @override
  String searchChipLabelFailed(String provider) {
    return '$provider, falha na pesquisa';
  }

  @override
  String searchChipLabelFailedRetry(String provider) {
    return '$provider, falha na pesquisa. Repetir';
  }

  @override
  String searchChipLabelCutShortRetry(String provider, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count resultados',
      one: '$count resultado',
      zero: '$count resultados',
    );
    return '$provider, $_temp0 até agora. Repetir';
  }

  @override
  String searchSectionResults(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count resultados',
      one: '$count resultado',
      zero: '$count resultados',
    );
    return '$_temp0';
  }

  @override
  String get searchTypeLive => 'Em direto';

  @override
  String searchHitCaption(String type, String year) {
    return '$type · $year';
  }

  @override
  String get searchIdleTitle => 'Procure nos seus fornecedores';

  @override
  String searchNoResultsFor(String query) {
    return 'Nenhum resultado para “$query”';
  }

  @override
  String get searchAllProviders => 'Procurar em todos';

  @override
  String get searchFailedTitle => 'A pesquisa não funcionou';

  @override
  String get searchSuggestions => 'Sugestões';

  @override
  String get searchClearRecents => 'Limpar';

  @override
  String get searchClearRecentsTitle => 'Limpar as pesquisas recentes?';

  @override
  String get searchClearRecentsBody =>
      'São limpas em Procurar e também na pesquisa de Explorar.';

  @override
  String searchFillSuggestion(String title) {
    return 'Colocar “$title” no campo de pesquisa';
  }

  @override
  String get clearRecentSearches => 'Limpar pesquisas recentes';

  @override
  String get searchBackClears => 'Voltar limpa a pesquisa';

  @override
  String get letterGridSpace => 'Espaço';

  @override
  String get letterGridBackspace => 'Apagar';

  @override
  String get letterGridKeyboard => 'Teclado do sistema';

  @override
  String get exploreFilters => 'Filtros';

  @override
  String exploreFiltersActive(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ativos',
      one: '$count ativo',
      zero: '$count ativos',
    );
    return 'Filtros, $_temp0';
  }

  @override
  String get exploreGenre => 'Género';

  @override
  String get exploreYear => 'Ano';

  @override
  String get exploreRating => 'Avaliação';

  @override
  String get exploreTitleLanguage => 'Idioma do título';

  @override
  String get exploreAnyGenre => 'Qualquer género';

  @override
  String get exploreAnyYear => 'Qualquer ano';

  @override
  String get exploreAnyRating => 'Qualquer avaliação';

  @override
  String exploreRatingAtLeast(int rating) {
    return '$rating+ estrelas';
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
  String get exploreClear => 'Limpar';

  @override
  String get exploreDone => 'Concluir';

  @override
  String get exploreRemoveFilter => 'Remover filtro';

  @override
  String get exploreTitleRomaji => 'Romaji';

  @override
  String get exploreTitleNative => 'Nativo';

  @override
  String get exploreTrendingTvShows => 'Tendências em séries';

  @override
  String get exploreAiringToday => 'Em emissão hoje';

  @override
  String get exploreAnimeTrending => 'Tendências do momento';

  @override
  String get exploreAnimeAiredRecently => 'Estreias recentes';

  @override
  String get exploreAnimeTopSeason => 'Destaques da temporada';

  @override
  String get exploreAnimeBestLastSeason => 'O melhor da temporada passada';

  @override
  String get exploreNeedsTmdbKey =>
      'A página Explorar precisa de uma chave do TMDB';

  @override
  String get exploreNeedsTmdbKeyHint =>
      'Os filmes e as séries vêm do TMDB. Anime e Stremio não precisam de chave.';

  @override
  String get exploreRowFailed => 'Não foi possível carregar esta lista';

  @override
  String get exploreLoadFailed => 'Não foi possível carregar Explorar';

  @override
  String exploreRated(String score) {
    return '★ $score';
  }

  @override
  String get titleTmdbUnreachable =>
      'O TMDB não responde, por isso não é possível encontrar fontes';

  @override
  String get sourcesCached => 'Em cache';

  @override
  String get sourcesOpensApp => 'Noutra app';

  @override
  String get libraryHistory => 'Histórico';

  @override
  String get libraryNoDownloadsHint =>
      'Os filmes e episódios que transferir são reproduzidos aqui, mesmo sem ligação.';

  @override
  String get libraryNoBookmarks => 'Ainda sem favoritos';

  @override
  String get libraryNoBookmarksHint =>
      'Adicione um título aos favoritos na página dele e ele aparece aqui.';

  @override
  String get libraryNoHistory => 'Ainda não há nada aqui';

  @override
  String get libraryNoHistoryHint => 'O que for vendo aparece aqui.';

  @override
  String get libraryDownloadsFailed =>
      'Não foi possível carregar as suas transferências';

  @override
  String get libraryBookmarksFailed =>
      'Não foi possível carregar os seus favoritos';

  @override
  String get libraryHistoryFailed =>
      'Não foi possível carregar o seu histórico';

  @override
  String get bookmark => 'Favorito';

  @override
  String get settingsFullScreenLine =>
      'A aplicação ocupa o ecrã inteiro e o reprodutor usa o esquema para TV, ideal para um computador ligado a um televisor.';

  @override
  String get settingsGeneralLine => 'Idioma, separador inicial, histórico';

  @override
  String get settingsSystemDefault => 'Padrão do sistema';

  @override
  String get settingsWatchHistoryOn => 'Usado para Continuar a Ver';

  @override
  String get searchChipSiteCheck => 'verificação';

  @override
  String searchChipLabelSiteCheck(String provider) {
    return '$provider, à espera da verificação do site';
  }

  @override
  String get searchCheckStateChecking => 'A verificar automaticamente…';

  @override
  String get searchCheckStateOpening => 'A abrir a verificação…';

  @override
  String get sourcesOpen => 'Abrir';

  @override
  String get sourcesPeerToPeer => 'P2P';

  @override
  String extensionFailedBlocked(String host) {
    return '$host bloqueou esta ligação; experimente sem VPN';
  }

  @override
  String extensionFailedHttp(String host, String status) {
    return '$host respondeu com o erro $status';
  }

  @override
  String get extensionNotHandled => 'Não aceita este tipo de título';

  @override
  String sourcesOfSystem(String system) {
    return 'Fontes do $system';
  }

  @override
  String get sourcesAsking => 'A consultar complementos…';

  @override
  String get sourcesSearchingLinks => 'A procurar fontes…';

  @override
  String sourcesFromAddons(int links, int addons) {
    String _temp0 = intl.Intl.pluralLogic(
      links,
      locale: localeName,
      other: '$links fontes',
      one: '$links fonte',
      zero: '$links fontes',
    );
    String _temp1 = intl.Intl.pluralLogic(
      addons,
      locale: localeName,
      other: '$addons complementos',
      one: '$addons complemento',
      zero: '$addons complementos',
    );
    return '$_temp0 de $_temp1';
  }

  @override
  String sourcesFound(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count fontes encontradas',
      one: '$count fonte encontrada',
      zero: '$count fontes encontradas',
    );
    return '$_temp0';
  }

  @override
  String sourcesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count fontes',
      one: '$count fonte',
      zero: '$count fontes',
    );
    return '$_temp0';
  }

  @override
  String sourcesCountUnavailable(int count, int unavailable) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count fontes',
      one: '$count fonte',
      zero: '$count fontes',
    );
    String _temp1 = intl.Intl.pluralLogic(
      unavailable,
      locale: localeName,
      other: '$unavailable indisponíveis',
      one: '$unavailable indisponível',
      zero: '$unavailable indisponíveis',
    );
    return '$_temp0, $_temp1';
  }

  @override
  String sourcesWorking(int count) {
    return '$count a funcionar';
  }

  @override
  String sourcesWorkingUnavailable(int working, int unavailable) {
    String _temp0 = intl.Intl.pluralLogic(
      unavailable,
      locale: localeName,
      other: '$unavailable indisponíveis',
      one: '$unavailable indisponível',
      zero: '$unavailable indisponíveis',
    );
    return '$working a funcionar, $_temp0';
  }

  @override
  String sourcesUnavailable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count indisponíveis',
      one: '$count indisponível',
      zero: '$count indisponíveis',
    );
    return '$_temp0';
  }

  @override
  String get sourcesTopPick => 'Melhor opção';

  @override
  String sourcesReady(int count) {
    return 'Prontas a reproduzir ($count)';
  }

  @override
  String get sourcesTested => 'Testadas';

  @override
  String get sourcesDirect => 'Diretas';

  @override
  String get sourcesNoneForTitle => 'Sem fontes para este título';

  @override
  String get sourcesWaiting => 'A aguardar…';

  @override
  String sourcesBlocked(int status) {
    return 'Bloqueada ($status)';
  }

  @override
  String sourcesNotFound(int status) {
    return 'Não encontrada ($status)';
  }

  @override
  String get sourcesUnreachable => 'Inacessível';

  @override
  String get sourcesTimedOut => 'Demorou demasiado';

  @override
  String get sourcesClearFilters => 'Limpar filtros';

  @override
  String get sourcesEmptyNoneOn =>
      'Não está ativado nenhum complemento ou scraper que encontre fontes. Adicione um em Extensões.';

  @override
  String get sourcesEmptyNoId =>
      'Este título não tem ID do TMDB nem do IMDb, por isso não é possível encontrar fontes';

  @override
  String get sourcesEmptyNotHandledAddons =>
      'Nenhum dos seus complementos tem fontes para este tipo de título.';

  @override
  String get sourcesEmptyNotHandledScrapers =>
      'Nenhum dos seus scrapers tem fontes para este tipo de título.';

  @override
  String get sourcesEmptyNotHandledBoth =>
      'Nenhum dos seus complementos ou scrapers tem fontes para este tipo de título.';

  @override
  String get sourcesEmptyNothingFoundAddons =>
      'Nenhum complemento encontrou fontes para este título.';

  @override
  String get sourcesEmptyNothingFoundBoth =>
      'Nenhum complemento ou scraper encontrou fontes para este título.';

  @override
  String get sourcesEmptyAllFailedAddons =>
      'Todos os complementos falharam. Verifique a ligação ou atualize os complementos.';

  @override
  String get sourcesEmptyAllFailedBoth =>
      'Todos os complementos e scrapers falharam. Verifique a ligação ou atualize as extensões.';

  @override
  String sourcesEmptySomeFailedAddons(int failed, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      failed,
      locale: localeName,
      other: '$failed de $total complementos falharam.',
      one: '$failed de $total complementos falhou.',
      zero: '$failed de $total complementos falharam.',
    );
    return 'Nenhuma fonte encontrada. $_temp0';
  }

  @override
  String sourcesEmptySomeFailedBoth(int failed, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      failed,
      locale: localeName,
      other: '$failed de $total complementos e scrapers falharam.',
      one: '$failed de $total complementos e scrapers falhou.',
      zero: '$failed de $total complementos e scrapers falharam.',
    );
    return 'Nenhuma fonte encontrada. $_temp0';
  }

  @override
  String get bookmarkRemoved => 'Removido dos favoritos';

  @override
  String get libraryUndo => 'Anular';

  @override
  String get libraryCantOpen =>
      'Este título não pode ser aberto a partir daqui.';

  @override
  String get libraryRemoveFailed =>
      'Não foi possível remover. Tente novamente.';

  @override
  String get libraryStillLoading =>
      'As extensões ainda estão a carregar. Tente novamente daqui a pouco.';

  @override
  String get historyTitle => 'Histórico de visualização';

  @override
  String get historyOff =>
      'O histórico está desativado, por isso nada de novo é adicionado.';

  @override
  String get libraryDownloadQueue => 'Fila de transferências';

  @override
  String get libraryInProgress => 'Em curso';

  @override
  String libraryCountDownloading(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString a transferir';
  }

  @override
  String libraryCountQueued(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString na fila';
  }

  @override
  String libraryCountWaiting(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString a aguardar';
  }

  @override
  String libraryCountPaused(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString em pausa';
  }

  @override
  String libraryCountFailed(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString falharam',
      one: '$countString falhou',
      zero: '$countString falharam',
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
      other: '$countString concluídos',
      one: '$countString concluído',
      zero: '$countString concluídos',
    );
    return '$_temp0';
  }

  @override
  String get libraryStatusQueued => 'Na fila';

  @override
  String get libraryStatusStarting => 'A iniciar';

  @override
  String get libraryStatusWaiting => 'A aguardar';

  @override
  String get libraryReasonNoSpace => 'Espaço insuficiente';

  @override
  String get libraryReasonConnection => 'A ligação caiu';

  @override
  String get libraryReasonNoAccess => 'Sem acesso à pasta';

  @override
  String get libraryReasonLink => 'O link já não funciona';

  @override
  String get libraryReasonNoLink => 'Nenhuma fonte encontrada';

  @override
  String get libraryFindsLink => 'A procurar um novo link';

  @override
  String get libraryReasonUnsupported => 'Este tipo não pode ser guardado';

  @override
  String get libraryFileGone =>
      'Ficheiro não encontrado. Foi movido ou apagado.';

  @override
  String get libraryFileOutOfReach =>
      'Não foi possível aceder à pasta. O cartão ou a unidade está ligado?';

  @override
  String libraryEpisodeNamed(String number, String name) {
    return '$number: $name';
  }

  @override
  String get libraryShowEpisodes => 'Mostrar episódios';

  @override
  String get libraryHideEpisodes => 'Ocultar episódios';

  @override
  String libraryArrived(String received, String total) {
    return '$received / $total';
  }

  @override
  String libraryArrivedAbout(String received, String total) {
    return '$received / cerca de $total';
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
    return 'Cerca de $size';
  }

  @override
  String get settingsGroupPreferences => 'Preferências';

  @override
  String get settingsGroupApp => 'Aplicação';

  @override
  String get settingsSkystreamLine => 'Repositórios e respetivas extensões';

  @override
  String get settingsNuvioLine => 'Scrapers que encontram fontes';

  @override
  String get settingsStremioLine => 'Catálogos, fontes e legendas';

  @override
  String get settingsAppLine => 'Opções de programador';

  @override
  String get settingsAboutLine => 'Programador, comunidade, versão';

  @override
  String get settingsNotSaved =>
      'Não foi possível guardar. A alteração mantém-se até fechar a aplicação.';

  @override
  String get settingsSkystream => 'Fornecedores do SkyStream';

  @override
  String get settingsApp => 'Dados e programador';

  @override
  String sourceNumber(int number) {
    return 'Fonte $number';
  }

  @override
  String get librarySelect => 'Selecionar';

  @override
  String librarySelectedCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString selecionadas',
      one: '$countString selecionada',
      zero: '$countString selecionadas',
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

    return '$selectedString de $countString selecionados';
  }

  @override
  String get librarySelectAll => 'Selecionar tudo';

  @override
  String get libraryDeselectAll => 'Desmarcar tudo';

  @override
  String get libraryCancelSelection => 'Cancelar seleção';

  @override
  String get librarySelectDone => 'Concluir';

  @override
  String get libraryDeleteSelected => 'Apagar seleção';

  @override
  String libraryDeleteCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Apagar $countString';
  }

  @override
  String get libraryDeleteOne => 'Apagar esta transferência?';

  @override
  String libraryDeleteEpisodes(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Apagar $countString episódios?',
      one: 'Apagar $countString episódio?',
      zero: 'Apagar $countString episódios?',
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
      other: 'Apagar $countString transferências?',
      one: 'Apagar $countString transferência?',
      zero: 'Apagar $countString transferências?',
    );
    return '$_temp0';
  }

  @override
  String libraryDeleteOneBody(String name) {
    return '“$name” será apagado deste dispositivo.';
  }

  @override
  String libraryDeleteManyBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Serão apagadas deste dispositivo.',
      one: 'Será apagada deste dispositivo.',
    );
    return '$_temp0';
  }

  @override
  String libraryDeleteFrees(String size) {
    return 'Isso liberta $size.';
  }

  @override
  String libraryDeletePartBody(String name) {
    return 'O que já foi transferido de “$name” será apagado.';
  }

  @override
  String libraryDeletePartsBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'A parte já transferida de cada uma será apagada.',
      one: 'A parte já transferida será apagada.',
    );
    return '$_temp0';
  }

  @override
  String get libraryRemoveQuestion => 'Remover da lista?';

  @override
  String libraryRemoveGone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Os ficheiros já não estão lá.',
      one: 'O ficheiro já não está lá.',
    );
    return '$_temp0';
  }

  @override
  String libraryRemoveOutOfReach(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Não é possível aceder aos ficheiros agora, por isso ficam onde estão.',
      one: 'Não é possível aceder ao ficheiro agora, por isso fica onde está.',
    );
    return '$_temp0';
  }

  @override
  String libraryRefusedOne(String name) {
    return 'Não foi possível apagar “$name”';
  }

  @override
  String libraryRefusedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Não foi possível apagar $count transferências',
      one: 'Não foi possível apagar $count transferência',
      zero: 'Não foi possível apagar $count transferências',
    );
    return '$_temp0';
  }

  @override
  String libraryRefusedBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Os ficheiros ficam onde estão. Remover só da lista?',
      one: 'O ficheiro fica onde está. Remover só da lista?',
    );
    return '$_temp0';
  }

  @override
  String get libraryKeep => 'Manter';

  @override
  String libraryStayOutOfReach(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count transferências continuam na lista. Não é possível aceder às pastas delas agora.',
      one:
          '$count transferência continua na lista. Não é possível aceder à pasta dela agora.',
      zero:
          '$count transferências continuam na lista. Não é possível aceder às pastas delas agora.',
    );
    return '$_temp0';
  }

  @override
  String libraryStayRefused(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Não foi possível apagar $count transferências, que continuam na lista.',
      one:
          'Não foi possível apagar $count transferência, que continua na lista.',
      zero:
          'Não foi possível apagar $count transferências, que continuam na lista.',
    );
    return '$_temp0';
  }

  @override
  String get libraryRemoveLater =>
      'Ainda não é possível remover. Tente novamente daqui a pouco.';

  @override
  String get libraryDeleted => 'Apagado';

  @override
  String get libraryCancelDownload => 'Cancelar transferência';

  @override
  String get libraryCancelQuestion => 'Cancelar esta transferência?';

  @override
  String libraryCancelBody(String size) {
    return 'A parte já transferida ($size) será apagada.';
  }

  @override
  String get libraryDownloadFailed => 'A transferência falhou';

  @override
  String libraryStartFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Não foi possível iniciar $count transferências. Tente novamente.',
      one: 'Não foi possível iniciar a transferência. Tente novamente.',
    );
    return '$_temp0';
  }

  @override
  String get libraryQueuedHint =>
      'Vai começar quando outra transferência terminar.';

  @override
  String get libraryWaits => 'Vai continuar automaticamente.';

  @override
  String get libraryWaitsNetwork =>
      'Sem ligação. Vai continuar automaticamente.';

  @override
  String get libraryWaitsBusy =>
      'O site está ocupado. Vai continuar automaticamente.';

  @override
  String get libraryOnlyWhileOpen =>
      'Só transfere enquanto o SkyStream está aberto.';

  @override
  String get libraryReasonTooLarge =>
      'Esta unidade não aceita ficheiros com mais de 4 GB';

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
  String get libraryPauseAll => 'Pausar tudo';

  @override
  String get libraryResumeAll => 'Retomar tudo';

  @override
  String get libraryDownloadAgain => 'Transferir novamente';

  @override
  String get libraryWaitingNetwork => 'Sem ligação';

  @override
  String get libraryWaitingBusy => 'Site ocupado';

  @override
  String libraryTimeLeft(String time) {
    return 'Restante: $time';
  }

  @override
  String get playerReasonUnsupported =>
      'este tipo de fonte não é reproduzido neste dispositivo';

  @override
  String get homePreviousSlide => 'Título anterior';

  @override
  String get homeNextSlide => 'Título seguinte';

  @override
  String get bookmarkAdded => 'Adicionado aos favoritos';

  @override
  String syncedRemoved(String title) {
    return 'Removido do Trakt: $title';
  }

  @override
  String get exploreSource => 'Conteúdo de Explorar';

  @override
  String get exploreSourceMovies => 'Filmes e séries';

  @override
  String get exploreSourceMoviesFrom => 'Filmes e séries do TMDB';

  @override
  String get exploreSourceAnimeFrom => 'Anime do AniList';

  @override
  String exploreSourceNamed(String source) {
    return 'Conteúdo de Explorar: $source';
  }

  @override
  String get exploreFilterOn => 'filtro ativo';

  @override
  String get searchProvidersNone => 'Nenhum fornecedor encontrado';

  @override
  String get homeRefresh => 'Recarregar';

  @override
  String get exploreHeroFailed => 'Não foi possível carregar estes títulos';

  @override
  String get exploreNothingMatches => 'Nada corresponde a estes filtros';

  @override
  String get exploreNothingHere => 'Nada aqui de momento';

  @override
  String get settingsGroupAccounts => 'Contas e rede';

  @override
  String get settingsLinkElsewhere =>
      'Abra este endereço no telemóvel ou no computador';

  @override
  String get settingsLinkNotOpened => 'Não foi possível abrir este endereço';

  @override
  String libraryEpisodeVoice(String episode, String voice) {
    return '$episode ($voice)';
  }

  @override
  String titleEpisodeNumber(int number) {
    return 'Episódio $number';
  }

  @override
  String get titleEpisodeNoName => 'Episódio';

  @override
  String titleEpisodesInRange(String range) {
    return 'Episódios $range';
  }

  @override
  String titleSpokenRating(String score) {
    return 'Avaliação: $score';
  }

  @override
  String titleSpokenMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count minutos',
      one: '$count minuto',
      zero: '$count minutos',
    );
    return '$_temp0';
  }

  @override
  String titleSpokenMinutesLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Faltam $count minutos',
      one: 'Falta $count minuto',
      zero: 'Faltam $count minutos',
    );
    return '$_temp0';
  }

  @override
  String titlePlayerNotInstalled(String player) {
    return '$player não está instalado, por isso foi usado o reprodutor integrado.';
  }

  @override
  String titlePlayerFailed(String player) {
    return '$player não conseguiu abrir isto, por isso foi usado o reprodutor integrado.';
  }

  @override
  String titlePlayerMayFail(String player) {
    return '$player pode não reproduzir esta fonte.';
  }

  @override
  String get sourcesRefresh => 'Recarregar';

  @override
  String get sourcesDetails => 'Detalhes';

  @override
  String get sourcesDetailsHide => 'Ocultar';

  @override
  String sourcesStatusAddons(int count) {
    return 'Estado dos complementos · $count';
  }

  @override
  String sourcesStatusScrapers(int count) {
    return 'Scrapers do Nuvio · $count';
  }

  @override
  String sourcesStatusBoth(int count) {
    return 'Complementos e scrapers · $count';
  }

  @override
  String sourcesTriedIds(String ids) {
    return 'IDs testados: $ids';
  }

  @override
  String get sourcesCopy => 'Copiar';

  @override
  String get sourcesCopied => 'Diagnóstico copiado';

  @override
  String get sourcesWhy => 'Porquê?';

  @override
  String get sourcesNoLink => 'Esta fonte não tem um link válido.';

  @override
  String sourcesOpenFailed(String name) {
    return 'Não foi possível abrir $name.';
  }

  @override
  String get seasonSpecials => 'Especiais';

  @override
  String get libraryNoticeRunning => 'A transferir';

  @override
  String get libraryNoticeFinished => 'Transferido';

  @override
  String get libraryNoticeStopped => 'Parou. Abra o SkyStream para continuar.';

  @override
  String playerNameAndState(String name, String state) {
    return '$name: $state';
  }

  @override
  String get watchParty => 'Ver em grupo';

  @override
  String get partyStart => 'Começar a ver em grupo';

  @override
  String get partyAbout =>
      'Cada pessoa usa as suas próprias extensões. O ponto do filme, as pausas e o chat são partilhados.';

  @override
  String get partyCode => 'Código para se juntar';

  @override
  String get partyShare => 'Partilhar';

  @override
  String partyInvitation(String title, String code) {
    return 'Vê $title comigo no SkyStream. Abre as Definições, escolhe “Juntar-se com um código” e escreve $code.';
  }

  @override
  String get partyHere => 'Quem está aqui';

  @override
  String get partyInvite => 'Convidar';

  @override
  String get partyChat => 'Chat';

  @override
  String partyYou(String name) {
    return '$name (eu)';
  }

  @override
  String get partyGuest => 'Participante';

  @override
  String get partyHost => 'Quem organiza';

  @override
  String get partyReady => 'Tudo pronto';

  @override
  String get partyLooking => 'A procurar uma fonte';

  @override
  String get partyNoSource => 'Sem fontes';

  @override
  String get partyAway => 'Ausente';

  @override
  String get partyTogether => 'Começar em conjunto';

  @override
  String get partyHostStarts => 'É quem organiza que inicia o filme.';

  @override
  String get partyComeBack => 'Voltar ao filme';

  @override
  String get partyMissing =>
      'Nenhuma das suas extensões tem este título. Escolha uma fonte por si e a reprodução acompanhará a do grupo.';

  @override
  String get partyByHand =>
      'Escolha uma fonte e a reprodução acompanhará a do grupo.';

  @override
  String get partyEveryone => 'Todos podem pausar';

  @override
  String get partyLeave => 'Sair do grupo';

  @override
  String get partyName => 'O seu nome';

  @override
  String get partyJoin => 'Juntar-se com um código';

  @override
  String get partyJoinLine =>
      'Para ver em conjunto com alguém que criou um grupo';

  @override
  String get partyJoinNow => 'Juntar-se';

  @override
  String get partyCodeWrong =>
      'Um código tem oito caracteres, entre letras e números.';

  @override
  String get partyConnecting => 'A ligar…';

  @override
  String get partyAgain => 'A ligar novamente…';

  @override
  String get partyNotThere =>
      'Nenhum grupo tem este código. Talvez já tenha terminado.';

  @override
  String get partyFull => 'Este grupo está completo.';

  @override
  String get partyTooMany =>
      'Demasiadas tentativas. Tente novamente daqui a uma hora.';

  @override
  String get partyClosed =>
      'De momento, não é possível ver em grupo. Tente novamente mais tarde.';

  @override
  String get partyOffline =>
      'Não foi possível contactar o grupo. Verifique a ligação.';

  @override
  String get partyOver => 'O grupo terminou.';

  @override
  String get partyMessage => 'Mensagem';

  @override
  String get partySend => 'Enviar';

  @override
  String get partyNoMessages => 'Ainda não há mensagens';

  @override
  String partyPaused(String name) {
    return 'Pausa para todos: $name';
  }

  @override
  String get partyYouPaused => 'Pôs em pausa para todos';

  @override
  String partyWaitingFor(String name) {
    return 'À espera de $name';
  }

  @override
  String partyWaitingForMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'À espera de $count pessoas',
      one: 'À espera de $count pessoa',
    );
    return '$_temp0';
  }

  @override
  String partyPeople(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count pessoas aqui',
      one: '$count pessoa aqui',
    );
    return '$_temp0';
  }

  @override
  String get partyOnlyHostPauses => 'Só quem organiza pode pausar';

  @override
  String get partyOnlyHostJumps => 'Só quem organiza pode recuar ou avançar';

  @override
  String get partyOnlyHostPicks => 'Só quem organiza pode escolher o que se vê';

  @override
  String get partyGoesOn => 'Ainda está no grupo.';

  @override
  String partySwitch(String title) {
    return 'Mudar para $title';
  }

  @override
  String get partyNoSwitch =>
      'De momento, não é possível escolher outro filme.';

  @override
  String playerOptionsSubtitles(String track) {
    return 'Opções, legendas: $track';
  }

  @override
  String get playerSeekBar => 'Barra de progresso';

  @override
  String playerSpokenHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count horas',
      one: '$count hora',
      zero: '$count horas',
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
      zero: '$count minutos',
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
      zero: '$count segundos',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenPlace(String time, String length) {
    return '$time de $length';
  }

  @override
  String get playerShowControls => 'Mostrar controlos';

  @override
  String get playerNextEpisode => 'Episódio seguinte';

  @override
  String playerNextEpisodeIn(int count) {
    return 'A seguir dentro de $count s';
  }

  @override
  String playerNextStartsAfter(int count) {
    return 'Começa automaticamente dentro de $count segundos';
  }

  @override
  String playerNextSkips(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Salta $count episódios filler',
      one: 'Salta $count episódio filler',
      zero: 'Salta $count episódios filler',
    );
    return '$_temp0';
  }

  @override
  String get settingsNotSavedUndone => 'Não foi possível guardar.';

  @override
  String get settingsPlayerLine => 'Gestos, reprodução, qualidade, botões';

  @override
  String get settingsPlayerGestures => 'Gestos no ecrã';

  @override
  String get settingsPlayerPlayback => 'Reprodução';

  @override
  String get settingsPlayerControls => 'Controlos';

  @override
  String get settingsMaximumVolume => 'Volume máximo';

  @override
  String settingsVolumeLouder(int percent) {
    return '$percent% · mais alto do que o original';
  }

  @override
  String settingsVolumeNoBoost(int percent) {
    return '$percent% · sem amplificação';
  }

  @override
  String get settingsMaximumVolumeHelp =>
      'Acima de 100%, o reprodutor torna o som mais alto do que foi gravado. Os filmes com som baixo ficam mais altos; os que já são altos podem distorcer.';

  @override
  String get settingsQualityFilter => 'Modo do filtro de qualidade';

  @override
  String get settingsQualityFilterAll => 'Mostrar todas (só ordenar)';

  @override
  String get settingsQualityFilterAllLine =>
      'As fontes são ordenadas pela sua preferência de qualidade, mas nenhuma é ocultada.';

  @override
  String get settingsQualityFilterHideBelow =>
      'Ocultar fontes abaixo da preferência';

  @override
  String get settingsQualityFilterHideBelowLine =>
      'Só aparecem fontes com a sua qualidade preferida ou superior. Se não houver nenhuma, aparecem todas.';

  @override
  String get settingsQualityFilterHideAbove =>
      'Ocultar fontes acima da preferência';

  @override
  String get settingsQualityFilterHideAboveLine =>
      'Só aparecem fontes com a sua qualidade preferida ou inferior (poupança de dados). Se não houver nenhuma, aparecem todas.';

  @override
  String get settingsQualityFilterNote =>
      'O limite deste filtro é a sua preferência de qualidade (Wi-Fi ou móvel).';

  @override
  String get settingsSubtitlesLine => 'Padrão, tamanho, cor, posição';

  @override
  String get settingsSubtitlesAppearance => 'Aspeto';

  @override
  String get settingsSubtitlesPreview => 'Pré-visualização das legendas';

  @override
  String get settingsNetworkLine => 'DNS sobre HTTPS, proxy do GitHub';

  @override
  String get settingsDnsLine =>
      'Consulta os endereços dos sites através de uma ligação encriptada, em toda a aplicação e nas extensões.';

  @override
  String settingsDnsSilent(String service) {
    return '$service · não responde, por isso é usado o DNS do dispositivo';
  }

  @override
  String get settingsDnsAddressNeeded =>
      'Introduza um endereço que comece por https://';

  @override
  String settingsDnsNoAnswer(String host) {
    return '$host não responde.';
  }

  @override
  String settingsDnsNotDns(String host) {
    return '$host responde, mas não como servidor de DNS sobre HTTPS.';
  }

  @override
  String settingsDnsRefused(String host) {
    return '$host recusa-se a responder a esta aplicação.';
  }

  @override
  String settingsDnsBlocksAds(String host) {
    return '$host · bloqueia anúncios';
  }

  @override
  String get settingsSaveAnyway => 'Guardar mesmo assim';

  @override
  String get libraryFolder => 'Local das transferências';

  @override
  String get libraryFolderUsual => 'Pasta Transferências deste dispositivo';

  @override
  String get libraryFolderOther => 'Outra pasta';

  @override
  String get libraryFolderOtherHint =>
      'Num cartão, numa unidade ou noutro local';

  @override
  String get libraryFolderNote =>
      'Os vídeos vão para uma pasta chamada Skystream nesse local. O que já transferiu fica onde está.';

  @override
  String get libraryFolderTrying =>
      'A verificar se a aplicação pode guardar aí…';

  @override
  String get libraryFolderFull => 'Já não há espaço nessa pasta.';

  @override
  String get libraryFolderNotAllowed =>
      'A aplicação não tem permissão para guardar aí. Pode mudar isso nas definições do dispositivo.';

  @override
  String get libraryFolderUnwritable =>
      'A aplicação não consegue guardar nessa pasta. Escolha outra.';

  @override
  String get libraryFolderGone =>
      'Não é possível aceder a essa pasta. A unidade ou o cartão ainda está ligado?';

  @override
  String get libraryFolderNoWindow =>
      'Este dispositivo não tem forma de escolher uma pasta.';

  @override
  String get libraryParallel => 'Transferências simultâneas';

  @override
  String libraryParallelCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count de cada vez',
      one: 'Uma de cada vez',
    );
    return '$_temp0';
  }

  @override
  String get libraryConnections => 'Ligações por transferência';

  @override
  String libraryConnectionsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ligações',
      one: 'Uma ligação',
    );
    return '$_temp0';
  }

  @override
  String get libraryConnectionsNote =>
      'Mais ligações podem ser mais rápidas. Alguns sites só permitem uma.';

  @override
  String get searchMoviesAndShows => 'Filmes e séries';

  @override
  String searchIn(String what) {
    return 'Procurar em: $what';
  }

  @override
  String searchStatusProviders(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count fornecedores',
      one: '$count fornecedor',
      zero: '$count fornecedores',
    );
    return '$_temp0';
  }

  @override
  String searchStatusAnswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count responderam',
      one: '$count respondeu',
      zero: '$count responderam',
    );
    return '$_temp0';
  }

  @override
  String searchStatusAllAnswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'todos responderam',
      one: 'respondeu',
    );
    return '$_temp0';
  }

  @override
  String searchStatusFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count falharam',
      one: '$count falhou',
      zero: '$count falharam',
    );
    return '$_temp0';
  }

  @override
  String searchStatusSiteChecks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count verificações de sites',
      one: '$count verificação de site',
      zero: '$count verificações de sites',
    );
    return '$_temp0';
  }

  @override
  String get searchOneSearching => 'A procurar…';

  @override
  String get searchOneSiteCheck => 'À espera da verificação do site';

  @override
  String searchOneSoFar(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count resultados',
      one: '$count resultado',
      zero: '$count resultados',
    );
    return '$_temp0 até agora';
  }

  @override
  String get gridAddonGone =>
      'Este complemento está desativado ou já não está instalado';

  @override
  String get gridManageAddons => 'Gerir complementos';

  @override
  String get exploreSourceStremioFrom => 'Catálogos dos seus complementos';

  @override
  String get exploreStremio => 'Explorar Stremio';

  @override
  String exploreAddonCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count complementos',
      one: '$count complemento',
      zero: '$count complementos',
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
      zero: '$count catálogos',
    );
    return '$_temp0';
  }

  @override
  String get exploreNoStreams =>
      'Nenhum dos seus complementos tem fontes ainda. Para reproduzir algo, instale um que tenha.';

  @override
  String get exploreNoAddons => 'Ainda sem complementos';

  @override
  String get exploreNoAddonsHint =>
      'Instale o Cinemeta para ter catálogos e depois um complemento que tenha fontes.';

  @override
  String get exploreNoCatalogs => 'Nenhum catálogo para explorar';

  @override
  String get exploreNoCatalogsHint =>
      'Nenhum dos seus complementos tem catálogo. O Cinemeta tem.';

  @override
  String get exploreCatalogsEmpty =>
      'Os seus catálogos estão vazios de momento';

  @override
  String get exploreSearchNone => 'Nenhum resultado encontrado';

  @override
  String get exploreSearchNoneHint =>
      'Experimente outro título ou confirme a ortografia.';

  @override
  String homeCheckRunning(String site) {
    return 'A verificar $site automaticamente…';
  }

  @override
  String get playerPlaysFromStartOnly =>
      'Esta fonte não permite avançar nem recuar. Só é reproduzida desde o início.';

  @override
  String get playerMinuteMissing =>
      'Neste vídeo falta uma parte com cerca de um minuto.';

  @override
  String get playerSubtitlesNotLoaded =>
      'Não foi possível carregar estas legendas.';

  @override
  String get playerAudioNotPlayable =>
      'Não é possível reproduzir essa faixa de áudio.';

  @override
  String get playerReasonUndecodable =>
      'este dispositivo não reproduz este formato de vídeo';

  @override
  String get settingsDefaultPlayerNote =>
      'O outro reprodutor já tem de estar instalado. O que vir nele não é adicionado ao seu histórico.';

  @override
  String get settingsLinkQrCode => 'Código QR deste endereço';

  @override
  String get accountSubtitleServices => 'Serviços de legendas';

  @override
  String get accountBuiltIn => 'Acesso integrado';

  @override
  String get accountOwnKey => 'A sua própria chave API';

  @override
  String get accountKeySaved => 'Chave API guardada';

  @override
  String get accountNotSet => 'Não configurado';

  @override
  String accountSignedInAs(String name) {
    return 'Sessão iniciada como $name';
  }

  @override
  String accountSetUp(String service) {
    return '$service está configurado.';
  }

  @override
  String get accountKeyOptional => 'Chave API (opcional)';

  @override
  String get accountKeyNeeded => 'Introduza a sua chave API.';

  @override
  String get accountBothOrNeither =>
      'Preencha o nome e a palavra-passe, ou nenhum dos dois.';

  @override
  String get accountShowPassword => 'Mostrar palavra-passe';

  @override
  String get accountCreate => 'Criar conta';

  @override
  String get accountGetKey => 'Obter chave';

  @override
  String get accountSubDlFetch =>
      'Ou inicie sessão para obter a chave. A palavra-passe não fica guardada.';

  @override
  String accountKeyUnknown(String service) {
    return '$service não reconhece esta chave. Copie-a de novo a partir da sua conta.';
  }

  @override
  String accountSignInRefused(String service) {
    return '$service não aceita este nome ou esta palavra-passe.';
  }

  @override
  String accountWithoutKey(String service) {
    return 'Esta conta do $service ainda não tem chave. Crie uma no site do serviço.';
  }

  @override
  String accountNoAnswer(String service) {
    return '$service não responde. Verifique a ligação.';
  }

  @override
  String accountPause(String service) {
    return '$service pede uma pausa. Tente novamente mais tarde.';
  }

  @override
  String accountPauseMinutes(String service, int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other:
          '$service pede uma pausa. Tente novamente dentro de $minutes minutos.',
      one: '$service pede uma pausa. Tente novamente dentro de um minuto.',
    );
    return '$_temp0';
  }

  @override
  String accountBlocked(String service) {
    return '$service respondeu com uma página web em vez de dados. A sua rede ou uma verificação contra robôs pode estar a bloqueá-lo. Experimente outra rede.';
  }

  @override
  String accountBlockedTryDns(String service) {
    return '$service respondeu com uma página web em vez de dados. A sua rede ou uma verificação contra robôs pode estar a bloqueá-lo. Experimente outra rede ou ative DNS sobre HTTPS em Definições › Rede.';
  }

  @override
  String accountUnreadable(String service) {
    return '$service deu uma resposta que o SkyStream não entende.';
  }

  @override
  String get accountUnprotected =>
      'O armazenamento protegido deste computador não aceita as credenciais do SkyStream. Ficam no ficheiro de definições da aplicação, onde outros programas podem lê-las.';

  @override
  String get settingsIntegrations => 'Integrações e metadados';

  @override
  String get settingsIntegrationsLine => 'Chave do TMDB, botões para saltar';

  @override
  String get settingsMetadata => 'Metadados';

  @override
  String get settingsSkipping => 'Botões para saltar';

  @override
  String get settingsAnimeSkip => 'AnimeSkip';

  @override
  String get settingsAnimeSkipLine =>
      'Encontra a introdução e os créditos de anime · Beta';

  @override
  String get settingsIntroDb => 'IntroDB';

  @override
  String get settingsIntroDbLine => 'Encontra a introdução de séries · Beta';

  @override
  String get accountTmdbKey => 'Chave API do TMDB';

  @override
  String get accountTmdbNuvio => 'A usar a chave do Nuvio';

  @override
  String get accountTmdbMissing =>
      'Não configurada. A página Explorar e os cartazes precisam de uma.';

  @override
  String get accountTmdbHelp =>
      'Os filmes e as séries de Explorar, os cartazes e as descrições vêm do TMDB. Ter a sua própria chave é grátis.';

  @override
  String get accountTmdbLongToken =>
      'Este é o token de acesso longo do TMDB. Copie a chave API, que é mais curta.';

  @override
  String get accountTmdbEnter => 'Introduzir chave';

  @override
  String get accountNuvioTmdbKey => 'Remover a chave do TMDB do Nuvio';

  @override
  String get accountNuvioTmdbKeyLine =>
      'Guardada antes para os plugins do Nuvio';

  @override
  String get accountNuvioTmdbRemove => 'Remover a chave do TMDB do Nuvio?';

  @override
  String get accountNuvioTmdbRemoveBody =>
      'Os plugins do Nuvio passam a usar a mesma chave que o resto da aplicação.';

  @override
  String accountSignInEnded(String service) {
    return 'A sua sessão no $service terminou.';
  }

  @override
  String get accountSignInAgain =>
      'Inicie sessão de novo em Definições › Contas.';

  @override
  String get accountTrakt => 'Trakt';

  @override
  String get accountSimkl => 'Simkl';

  @override
  String get accountMyAnimeList => 'MyAnimeList';

  @override
  String get accountAniList => 'AniList';

  @override
  String get accountTracking => 'Acompanhamento';

  @override
  String get accountSectionLine => 'Legendas, acompanhamento, Debrid e mais';

  @override
  String get accountConnected => 'Ligado';

  @override
  String get accountNotConnected => 'Não ligado';

  @override
  String get accountEnded => 'Esta sessão terminou. Inicie sessão de novo.';

  @override
  String get accountStuck =>
      'O SkyStream não consegue ler as credenciais guardadas. Tente novamente ou volte a iniciar sessão.';

  @override
  String get accountStuckKeyring =>
      'O SkyStream não consegue ler as credenciais guardadas. Desbloqueie o seu porta-chaves ou volte a iniciar sessão.';

  @override
  String accountConnect(String service) {
    return 'Ligar ao $service';
  }

  @override
  String accountCodeHelpOpen(String service) {
    return 'Abra a página do $service e autorize lá o SkyStream. O código já vai preenchido.';
  }

  @override
  String get accountCodeHelpScan => 'Ou leia o código QR com o telemóvel.';

  @override
  String get accountCodeHelpTv =>
      'Leia o código QR com o telemóvel, ou vá ao endereço em qualquer dispositivo e escreva o código. Depois, autorize lá o SkyStream.';

  @override
  String accountCodeOpen(String site) {
    return 'Abrir $site';
  }

  @override
  String get accountCodeCopy => 'Copiar código';

  @override
  String get accountCodeAsking => 'A obter um código…';

  @override
  String accountCodeWaiting(String service) {
    return 'À espera do $service…';
  }

  @override
  String accountCodeTrying(String service) {
    return '$service não responde. A tentar de novo…';
  }

  @override
  String accountCodeNoBrowser(String address) {
    return 'Nenhum navegador abriu. Vá a $address em qualquer dispositivo e escreva o código.';
  }

  @override
  String get accountCodeExpired => 'O código expirou.';

  @override
  String get accountCodeNew => 'Obter novo código';

  @override
  String accountDeclined(String service) {
    return 'Recusou o acesso no $service.';
  }

  @override
  String accountReadOnly(String service) {
    return '$service só deu permissão de leitura, por isso não foi possível enviar nada. Autorize o SkyStream também a escrever.';
  }

  @override
  String accountWrongApp(String service) {
    return '$service não aceita esta versão do SkyStream. Uma atualização pode ajudar.';
  }

  @override
  String get accountNotKept =>
      'Este dispositivo não conseguiu guardar as credenciais, por isso a conta não ficou ligada.';

  @override
  String get accountNoOwnBrowser =>
      'O navegador próprio do SkyStream não arranca.';

  @override
  String get accountNoOwnBrowserWindows =>
      'O navegador próprio do SkyStream não arranca. No Windows 10, precisa do WebView2 Runtime da Microsoft.';

  @override
  String accountNotConnectedTitle(String service) {
    return 'Não foi possível ligar a conta do $service';
  }

  @override
  String accountIsConnected(String service) {
    return 'A conta do $service está ligada.';
  }

  @override
  String get accountDisconnect => 'Desligar';

  @override
  String accountDisconnectAsk(String service) {
    return 'Desligar do $service?';
  }

  @override
  String accountDisconnectBody(String service) {
    return 'O que viu fica no $service.';
  }

  @override
  String accountDisconnectWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count registos do que viu ainda não foram enviados e vão perder-se.',
      one: 'Um registo do que viu ainda não foi enviado e vai perder-se.',
    );
    return '$_temp0';
  }

  @override
  String accountEndedTitle(String service) {
    return 'A sua sessão no $service terminou';
  }

  @override
  String accountStuckTitle(String service) {
    return 'O SkyStream não consegue ler as suas credenciais do $service';
  }

  @override
  String accountRenewBody(String service) {
    return 'Inicie sessão de novo para continuar a sincronizar o que vê. Se desligar, o que viu fica no $service.';
  }

  @override
  String accountRenewWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count registos do que viu ainda não foram enviados. Se desligar, vão perder-se.',
      one: 'Um registo do que viu ainda não foi enviado. Se desligar, vai perder-se.',
    );
    return '$_temp0';
  }

  @override
  String get accountRenew => 'Iniciar sessão';

  @override
  String get playerTooHeavy =>
      'Este vídeo é demasiado pesado para este dispositivo.';

  @override
  String playerTooHeavyLighter(String options, String tab) {
    return 'Este vídeo é demasiado pesado para este dispositivo. Mais leve: $options › $tab';
  }

  @override
  String get playerReasonNotSafe =>
      'a ligação não é segura, verifique a data e a hora do dispositivo';

  @override
  String get playerReasonLinkGone => 'o link já não funciona';

  @override
  String get playerPanelSourceSoftware => 'Descodificado por software';

  @override
  String get playerPanelSourceChecked => 'Passou na verificação do site';

  @override
  String get playerPanelAudioUnread =>
      'Não foi possível ler as faixas de áudio';

  @override
  String get playerPanelAudioDelayKept => 'Memorizado para este título';

  @override
  String get playerPanelTrackForced => 'Forçada';

  @override
  String get playerPanelTrackSdh => 'SDH';

  @override
  String get playerPanelTrackCommentary => 'Comentários';

  @override
  String get playerPanelSubtitleFailed => 'Falha ao carregar · Repetir';

  @override
  String get playerPanelSubtitleUnread => 'Não foi possível ler as legendas';

  @override
  String get playerPanelSubtitleNoEpisode =>
      'Este episódio não está no ficheiro';

  @override
  String get playerPanelSubtitleNoPicker =>
      'Este dispositivo não tem uma aplicação para escolher ficheiros';

  @override
  String get playerPanelSubtitleSecond => 'Segunda legenda';

  @override
  String get playerSearchAllLanguages => 'Todos os idiomas';

  @override
  String get playerStyleStyled => 'Legendas estilizadas';

  @override
  String get playerStyleAsMade => 'Como no original';

  @override
  String get playerStyleMine => 'O meu estilo';

  @override
  String get playerStatsEngine => 'Motor';

  @override
  String get playerStatsPicture => 'Imagem';

  @override
  String get playerStatsVideo => 'Vídeo';

  @override
  String get playerStatsHardware => 'hardware';

  @override
  String get playerStatsSoftware => 'software';

  @override
  String get playerStatsBuffer => 'Buffer';

  @override
  String get playerStatsDropped => 'Fotogramas perdidos';

  @override
  String get playerStatsRow => 'Estatísticas de reprodução';

  @override
  String get playerStatsRowLine =>
      'Mostra descodificador, taxa de bits, buffer e fotogramas perdidos sobre o filme';

  @override
  String get playerSeekPicturesRow => 'Imagens na barra de progresso';

  @override
  String get playerSubtitleLanguageAuto =>
      'O idioma da aplicação, ou inglês se não houver legendas nele';

  @override
  String playerStartupTrying(String source) {
    return 'A tentar $source';
  }

  @override
  String get playerStartupChecking => 'A verificar as fontes…';

  @override
  String get playerStartupHeld => 'Escolha uma fonte';

  @override
  String get playerStartupChooseFile => 'Escolha um ficheiro';

  @override
  String playerStartupFiles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ficheiros',
      one: '$count ficheiro',
      zero: '$count ficheiros',
    );
    return '$_temp0';
  }

  @override
  String get playerStartupTryAgain => 'Repetir';

  @override
  String get playerStartupElsewhere => 'Abrir noutro reprodutor';

  @override
  String playerStartupElsewhereIn(String player) {
    return 'Abrir em $player';
  }

  @override
  String playerStartupElsewhereLost(String player, String headers) {
    return '$player não consegue enviar $headers, e esta fonte pode precisar disso.';
  }

  @override
  String playerStartupElsewhereOver(String player) {
    return '$player começa do início.';
  }

  @override
  String playerStartupElsewhereMissing(String player) {
    return '$player não está neste dispositivo.';
  }

  @override
  String playerStartupElsewhereFailed(String player) {
    return '$player não abriu o link.';
  }

  @override
  String get nuvioSearchForStreams => 'Procurar fontes';

  @override
  String get stremioSearchAddons => 'Procurar nos complementos';

  @override
  String sourcesDebridSending(String service) {
    return 'A enviar o magnet para $service…';
  }

  @override
  String get sourcesDebridReading => 'A ler o conteúdo do torrent…';

  @override
  String sourcesDebridPreparing(String service) {
    return '$service: a preparar…';
  }

  @override
  String sourcesDebridFetching(String service, int percent) {
    return '$service: a transferir $percent%';
  }

  @override
  String get sourcesDebridUnlocking => 'A desbloquear o link direto…';

  @override
  String get titleForgetFailed =>
      'Não foi possível remover este título do histórico';

  @override
  String get titleStillLoading =>
      'Ainda a carregar. Este demora mais do que o normal.';

  @override
  String get titleOpening => 'A abrir…';

  @override
  String get titleBookmarked => 'Nos favoritos';

  @override
  String get titleNameCopied => 'Copiado para a área de transferência';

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
    return 'Episódio $number da temporada $season';
  }

  @override
  String get titleNextEpisode => 'Próximo episódio';

  @override
  String titleAirsIn(String episode) {
    return '$episode estreia daqui a';
  }

  @override
  String get titleAiringNow => 'Em emissão agora';

  @override
  String titleDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days dias',
      one: '$days dia',
      zero: '$days dias',
    );
    return '$_temp0';
  }

  @override
  String titleHours(int hours) {
    return '$hours h';
  }

  @override
  String get titleSortAscending => 'Ordenar episódios, ascendente';

  @override
  String get titleSortDescending => 'Ordenar episódios, descendente';

  @override
  String titleSpokenRange(int from, int to) {
    return 'Episódios $from a $to';
  }

  @override
  String titleChangeRange(String episodes) {
    return '$episodes, mudar intervalo';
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
  String get titleMarkUnwatched => 'Marcar como não visto';

  @override
  String get titleMarkUpTo => 'Marcar este e os anteriores como vistos';

  @override
  String titleMarkedWatched(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString episódios marcados como vistos',
      one: '$countString episódio marcado como visto',
      zero: '$countString episódios marcados como vistos',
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
      other: '$countString episódios marcados como não vistos',
      one: '$countString episódio marcado como não visto',
      zero: '$countString episódios marcados como não vistos',
    );
    return '$_temp0';
  }

  @override
  String titleUndoMarks(String what) {
    return 'Anular: $what';
  }

  @override
  String titleUndoIsAbove(String what) {
    return '$what. O botão Anular está por cima dos episódios.';
  }

  @override
  String get titleMarksUndone => 'Anulado';

  @override
  String get titleUndoFailed => 'Não foi possível anular. Tente novamente.';

  @override
  String titleMarkNoSeason(String season) {
    return 'Não foi possível carregar $season. Nada foi marcado.';
  }

  @override
  String get titleMarksNotSaved =>
      'Não foi possível guardar. Nada foi marcado.';

  @override
  String titleLoadingSeason(String season) {
    return 'A carregar $season…';
  }

  @override
  String get titleSelectEpisodes => 'Selecionar episódios';

  @override
  String get titleSelectThis => 'Selecionar';

  @override
  String titleSelectedCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString selecionados',
      one: '$countString selecionado',
      zero: '$countString selecionados',
    );
    return '$_temp0';
  }

  @override
  String get titleSelectAll => 'Selecionar tudo';

  @override
  String titleSelectWhole(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Todos os $countString';
  }

  @override
  String get titleSelectSeasons => 'Todas as temporadas';

  @override
  String get titleStopSelecting => 'Parar de selecionar';

  @override
  String get titleUnwatched => 'Não visto';

  @override
  String titleSelectNoSeason(String season) {
    return 'Não foi possível carregar $season. Nada mais foi selecionado.';
  }

  @override
  String get titleFiller => 'Filler';

  @override
  String get titleRecap => 'Recapitulação';

  @override
  String get titleSkipFiller => 'Saltar episódios filler';

  @override
  String get titleSkipFillerLine => 'Fillers e recapitulações';

  @override
  String get titleCast => 'Elenco';

  @override
  String titleCastVoice(String name) {
    return 'Voz: $name';
  }

  @override
  String get titleTrailers => 'Trailers e extras';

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
      other: '$asked fornecedores',
      one: '$asked fornecedor',
      zero: '$asked fornecedores',
    );
    return '$having de $_temp0';
  }

  @override
  String titleSourcesSearched(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Pesquisa feita em $count fornecedores',
      one: 'Pesquisa feita em $count fornecedor',
      zero: 'Pesquisa feita em $count fornecedores',
    );
    return '$_temp0';
  }

  @override
  String titleSourcesUnanswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count fornecedores não responderam',
      one: '$count fornecedor não respondeu',
      zero: '$count fornecedores não responderam',
    );
    return '$_temp0';
  }

  @override
  String get titleSourcesSearching => 'A procurar nos seus fornecedores';

  @override
  String get titleMoreLikeThis => 'Títulos semelhantes';

  @override
  String get nuvioChooseEpisode => 'Escolher um episódio';

  @override
  String nuvioScraperCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count scrapers',
      one: '$count scraper',
      zero: '$count scrapers',
    );
    return '$_temp0';
  }

  @override
  String stremioSearchAddonsForEpisode(int season, int episode) {
    return 'Procurar nos complementos: T$season E$episode';
  }

  @override
  String stremioAddonCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count complementos',
      one: '$count complemento',
      zero: '$count complementos',
    );
    return '$_temp0';
  }

  @override
  String sourcesCountNotSaved(int count, int others) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count fontes',
      one: '$count fonte',
      zero: '$count fontes',
    );
    String _temp1 = intl.Intl.pluralLogic(
      others,
      locale: localeName,
      other: '$others não podem ser guardadas',
      one: '$others não pode ser guardada',
      zero: '$others não podem ser guardadas',
    );
    return '$_temp0, $_temp1';
  }

  @override
  String get titleTorrentsStay =>
      'Neste dispositivo, os torrents são reproduzidos no reprodutor integrado.';

  @override
  String titleTorrentRefused(String player) {
    return 'O sistema não deixou o SkyStream continuar ativo por trás de $player, por isso foi usado o reprodutor integrado.';
  }

  @override
  String titleTorrentUnclear(String player) {
    return 'Este torrent tem vários vídeos e $player não consegue perguntar qual, por isso foi usado o reprodutor integrado.';
  }

  @override
  String get sourcesByHand => 'Procurar manualmente';

  @override
  String get sourcesByHandHelp =>
      'Escreva um título ou um ID do TMDB. Só os scrapers do Nuvio são consultados de novo.';

  @override
  String get sourcesByHandField => 'Título ou ID do TMDB';

  @override
  String get sourcesByHandNeedsKey =>
      'Sem uma chave do TMDB só funciona um ID, como tmdb:603.';

  @override
  String get sourcesByHandImdbNeedsKey =>
      'Um ID do IMDb precisa de uma chave do TMDB. Um ID do TMDB funciona sem ela.';

  @override
  String get sourcesByHandIsFilm =>
      'Esse endereço é de um filme, e isto é uma série.';

  @override
  String get sourcesByHandIsSeries =>
      'Esse endereço é de uma série, e isto é um filme.';

  @override
  String get sourcesByHandFailed =>
      'Não foi possível consultar o TMDB. Um ID funciona mesmo assim.';

  @override
  String sourcesByHandId(String id) {
    return 'ID do TMDB $id';
  }

  @override
  String get sourcesByHandReset => 'Repor';

  @override
  String sourcesSearchingFor(String title) {
    return 'A procurar: $title';
  }

  @override
  String get titleFindStreams => 'Ir para as fontes';

  @override
  String get titleDirectLinks => 'Mais fontes';

  @override
  String get titleDirectFromScrapers =>
      'Fontes encontradas pelo ID do TMDB, as melhores primeiro.';

  @override
  String get titleDirectFromAddons =>
      'Dos seus complementos, as melhores primeiro.';

  @override
  String get titleDirectFromBoth =>
      'Dos seus complementos e scrapers, as melhores primeiro.';

  @override
  String get titleStreamsFromAddons => 'Fontes dos seus complementos ativados';

  @override
  String get titleNoAddonHasIt =>
      'Nenhum dos seus complementos tem fontes para este título.';

  @override
  String get titleNoDirectNotLinked =>
      'Este anime não está associado ao TMDB, por isso não é possível encontrar mais fontes.';

  @override
  String get titleNoDirectNeedsKey =>
      'A aplicação não tem uma chave do TMDB, por isso não é possível encontrar mais fontes.';

  @override
  String get titleNoDirectKeyRefused =>
      'O TMDB recusou a chave, por isso não é possível encontrar mais fontes.';

  @override
  String get titleNoDirectUnreachable =>
      'O TMDB não responde, por isso não é possível encontrar mais fontes.';

  @override
  String get titleDetailRelease => 'Lançamento';

  @override
  String get titleDetailAwards => 'Prémios';

  @override
  String get titleDetailAddon => 'Complemento';

  @override
  String get titleDetailImdbId => 'ID do IMDb';

  @override
  String get titleStatusRumored => 'Rumor';

  @override
  String get titleStatusPlanned => 'Em planeamento';

  @override
  String get titleStatusInProduction => 'Em produção';

  @override
  String get titleStatusPostProduction => 'Pós-produção';

  @override
  String get titleStatusReleased => 'Lançado';

  @override
  String get titleStatusReturning => 'Terá novos episódios';

  @override
  String get titleStatusEnded => 'Terminada';

  @override
  String get titleStatusPilot => 'Piloto';

  @override
  String get titleStatusNotReleased => 'Ainda não lançado';

  @override
  String get titleStatusOnHiatus => 'Em pausa';

  @override
  String titleCreditDirector(String names) {
    return 'Realização: $names';
  }

  @override
  String titleCreditCreator(String names) {
    return 'Criação: $names';
  }

  @override
  String titleCreditWriter(String names) {
    return 'Argumento: $names';
  }

  @override
  String titleNamesAndOthers(String names, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$names e mais $count',
    );
    return '$_temp0';
  }

  @override
  String get downloadIsQueued => 'Transferência na fila';

  @override
  String get downloadIsStarting => 'A iniciar a transferência';

  @override
  String downloadIsRunning(String percent) {
    return 'A transferir $percent';
  }

  @override
  String get downloadIsPaused => 'Transferência em pausa';

  @override
  String get downloadIsWaiting => 'Transferência a aguardar';

  @override
  String downloadPercentSpoken(int percent) {
    final intl.NumberFormat percentNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String percentString = percentNumberFormat.format(percent);

    return '$percentString por cento';
  }

  @override
  String get titleDetailWriter => 'Argumento';

  @override
  String get titleProduction => 'Produção';

  @override
  String titleTagline(String tagline) {
    return '“$tagline”';
  }

  @override
  String get titleSelectSource => 'Selecionar fonte';

  @override
  String get titleDownloadChecking => 'A verificar…';

  @override
  String get titleDownloadSizeUnknown => 'Tamanho desconhecido';

  @override
  String get titleDownloadToUsual =>
      'Será guardado na sua pasta Transferências';

  @override
  String titleDownloadToFolder(String folder) {
    return 'Será guardado em $folder';
  }

  @override
  String get titleDownloadToApp =>
      'Será guardado nos ficheiros do próprio SkyStream';

  @override
  String get titleDownloadNone => 'Nenhuma destas fontes pode ser guardada.';

  @override
  String get titleDownloadBegun => 'Transferência iniciada';

  @override
  String titleDownloadMore(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Depois, mais $countString episódios, cada um de uma fonte como esta',
      one: 'Depois, mais $countString episódio, de uma fonte como esta',
      zero:
          'Depois, mais $countString episódios, cada um de uma fonte como esta',
    );
    return '$_temp0';
  }

  @override
  String titleDownloadFirstOf(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Primeiro de $countString';
  }

  @override
  String titleDownloadsBegun(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'A transferir $countString episódios',
      one: 'A transferir $countString episódio',
      zero: 'A transferir $countString episódios',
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

    return 'Só foi possível adicionar $countString de $totalString episódios às suas transferências.';
  }

  @override
  String get titleDownloadOpenSettings => 'Definições do sistema';

  @override
  String get titleNoEpisodesNotLinked =>
      'Este anime não está associado ao TMDB, por isso não é possível listar os episódios.';

  @override
  String get titleNoEpisodesNeedsKey =>
      'A aplicação não tem uma chave do TMDB, por isso não é possível listar os episódios.';

  @override
  String get titleNoEpisodesKeyRefused =>
      'O TMDB recusou a chave, por isso não é possível listar os episódios.';

  @override
  String get titleNoEpisodesUnreachable =>
      'O TMDB não responde, por isso não é possível listar os episódios.';

  @override
  String get titleCopyOutOfReach =>
      'Não é possível aceder à cópia transferida. O cartão ou a unidade está ligado?';

  @override
  String get titleSelectEpisode => 'Selecionar episódio';

  @override
  String get playerReasonLinkNotRenewed =>
      'o link expirou e não foi possível renová-lo';

  @override
  String get extFilesMissing => 'Faltam os ficheiros';

  @override
  String get extFaultEmpty => 'Introduza um endereço ou um código';

  @override
  String get extFaultEmptyAddress => 'Introduza um endereço';

  @override
  String get extFaultBadAddress => 'Isso não é um endereço web nem um código';

  @override
  String get extFaultNoAddress => 'Isso não é um endereço web';

  @override
  String get extFaultUnknownCode =>
      'Nenhum repositório tem esse código. Confirme como se escreve.';

  @override
  String get extFaultCodeServiceBusy =>
      'O serviço que conhece os códigos está ocupado. Tente novamente dentro de um minuto ou introduza o endereço do próprio repositório.';

  @override
  String extFaultWebPage(String what) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'Esse endereço mostra uma página web. O endereço de um complemento leva a um ficheiro, muitas vezes manifest.json.',
      'other': 'Esse endereço mostra uma página web. O endereço de um repositório leva a um ficheiro, que muitas vezes acaba em .json.',
    });
    return '$_temp0';
  }

  @override
  String extFaultNotARepository(String what) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'Há um ficheiro nesse endereço, mas não é um complemento',
      'other': 'Há um ficheiro nesse endereço, mas não é um repositório',
    });
    return '$_temp0';
  }

  @override
  String get extFaultBroken =>
      'O ficheiro está danificado e não pode ser lido. Só quem o publica pode corrigi-lo.';

  @override
  String get extFaultChangedKind =>
      'Este endereço tem algo diferente de antes. Remova-o e volte a adicioná-lo.';

  @override
  String get extFollowAgain =>
      'Este endereço tem agora um só repositório, não uma lista. Deixe de o seguir e adicione-o de novo.';

  @override
  String get extFaultEmptyList => 'Não há nada para instalar na lista';

  @override
  String extFaultTooMany(String count) {
    return 'A lista é maior do que esta aplicação consegue ler ($count no máximo)';
  }

  @override
  String extFaultNoHost(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes':
          'Não foi possível encontrar $host. Verifique a ligação e o endereço.',
      'other': 'Não foi possível encontrar esse endereço. Verifique-o, bem como a ligação.',
    });
    return '$_temp0';
  }

  @override
  String extFaultNoConnection(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes':
          'Não foi possível ligar a $host. Verifique a ligação ou tente mais tarde.',
      'other':
          'Não foi possível ligar. Verifique a ligação ou tente mais tarde.',
    });
    return '$_temp0';
  }

  @override
  String extFaultTimeout(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host demora demasiado a responder. Tente novamente mais tarde.',
      'other': 'Demora demasiado a responder. Tente novamente mais tarde.',
    });
    return '$_temp0';
  }

  @override
  String extFaultInsecure(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes':
          'A ligação a $host não é segura. Verifique a data e a hora do dispositivo.',
      'other':
          'A ligação não é segura. Verifique a data e a hora do dispositivo.',
    });
    return '$_temp0';
  }

  @override
  String extFaultGithubProxy(String reason) {
    return '$reason Se o GitHub estiver bloqueado onde está, ative Proxy do GitHub.';
  }

  @override
  String get extFaultNotFound => 'Não há nada nesse endereço';

  @override
  String extFaultRefused(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host recusa-se a responder a esta aplicação',
      'other': 'O servidor recusa-se a responder a esta aplicação',
    });
    return '$_temp0';
  }

  @override
  String extFaultRateLimited(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host pede uma pausa. Tente novamente dentro de alguns minutos.',
      'other': 'O servidor pede uma pausa. Tente novamente dentro de alguns minutos.',
    });
    return '$_temp0';
  }

  @override
  String extFaultServerError(String known, String host, String number) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes':
          '$host tem um problema neste momento (erro $number). Tente mais tarde.',
      'other':
          'O servidor tem um problema neste momento (erro $number). Tente mais tarde.',
    });
    return '$_temp0';
  }

  @override
  String extFaultTooLarge(String size) {
    return 'Demasiado grande para carregar ($size no máximo)';
  }

  @override
  String get extFaultNoRoom =>
      'Os seus repositórios juntos são demasiado grandes. Remova primeiro um deles.';

  @override
  String get extFaultBadDownload => 'A transferência está danificada';

  @override
  String get extFaultWrongPlugin =>
      'O ficheiro transferido é de outra extensão, não da que está na lista, por isso não foi instalado';

  @override
  String get extFaultNameClash =>
      'Uma extensão instalada usa o mesmo nome de pasta';

  @override
  String get extFaultReservedName =>
      'O nome está reservado para esta aplicação, por isso não é possível instalar';

  @override
  String get extFaultNoSpace => 'Já não há espaço neste dispositivo';

  @override
  String get extFaultMemory =>
      'Precisa de mais memória RAM do que este dispositivo pode dar';

  @override
  String get extFaultHung =>
      'Deixou de responder duas vezes. Terá outra oportunidade quando a aplicação voltar a arrancar.';

  @override
  String get extFaultLoadFailed => 'Não é possível carregar';

  @override
  String extFaultLoadFailedWhy(String words) {
    return 'Não é possível carregar: $words';
  }

  @override
  String get playerPipRowOn =>
      'O vídeo também continua numa janela pequena quando sai da aplicação';

  @override
  String get playerPictureInPicture => 'Ecrã no ecrã';

  @override
  String get playerInPictureInPicture => 'A reproduzir em modo ecrã no ecrã';

  @override
  String get playerBringPictureBack => 'Trazer a imagem de volta';

  @override
  String playerSpokenLeft(String time, String length) {
    return 'Restante: $time de $length';
  }

  @override
  String get playerShowTimeLeft => 'Mostrar o tempo restante';

  @override
  String get playerShowTimePlayed => 'Mostrar o tempo decorrido';

  @override
  String get playerAutoplayNextTitle => 'Reproduzir o episódio seguinte';

  @override
  String get playerAutoplayNextOn =>
      'O episódio seguinte começa automaticamente quando um termina';

  @override
  String get playerAutoplayNextOff =>
      'O episódio seguinte é sugerido, mas não começa automaticamente';

  @override
  String get settingsSkipFillerLine =>
      'Salta os fillers e as recapitulações de anime';

  @override
  String get playerBufferLength => 'Duração do buffer';

  @override
  String playerBufferLengthUpTo(int minutes) {
    return 'Até $minutes min';
  }

  @override
  String get playerBufferLengthNote =>
      'Um buffer maior aguenta melhor uma ligação que vai e vem. O limite é a memória RAM: quanto melhor a imagem, menos minutos cabem.';

  @override
  String playerBufferLengthUpToHls(int minutes) {
    return 'Até $minutes min; vídeos HLS, até 2 min';
  }

  @override
  String get playerDecoder => 'Descodificador';

  @override
  String get playerDecoderAutoLine => 'O que for melhor para este dispositivo';

  @override
  String get playerDecoderDeviceFirst => 'Primeiro o dispositivo';

  @override
  String get playerDecoderDeviceFirstLine =>
      'A aplicação descodifica o que o dispositivo não consegue';

  @override
  String get playerDecoderAppFirst => 'Primeiro a aplicação';

  @override
  String get playerDecoderAppFirstLine =>
      'Experimente quando a imagem tiver defeitos. Gasta mais energia';

  @override
  String get playerDecoderDeviceOnly => 'Só o dispositivo';

  @override
  String get playerDecoderDeviceOnlyLine =>
      'O que o dispositivo não descodifica não é reproduzido';

  @override
  String get playerDecoderAppSound =>
      'Imagem pelo dispositivo, som pela aplicação';

  @override
  String get playerDecoderAppSoundLine =>
      'Experimente quando o som faltar ou falhar';

  @override
  String get playerDecoderDeviceSound =>
      'Imagem pelo dispositivo, som primeiro pelo dispositivo';

  @override
  String get playerDecoderDeviceSoundLine =>
      'A aplicação descodifica só o som que o dispositivo não consegue';

  @override
  String get playerDecoderSwitchOn =>
      'A placa gráfica descodifica os vídeos, o que poupa energia';

  @override
  String get playerDecoderSwitchOff =>
      'O processador descodifica os vídeos. Pode ajudar quando a imagem tem defeitos';

  @override
  String get playerNightMode => 'Modo noturno';

  @override
  String get playerNightModeLine =>
      'Aumenta as vozes baixas e reduz o som das cenas ruidosas';

  @override
  String get playerNightModeNotHls =>
      'Aumenta as vozes baixas e reduz o som das cenas ruidosas, mas não em vídeos HLS';

  @override
  String get playerPassthrough => 'Passagem direta de áudio';

  @override
  String get playerPassthroughAutoLine =>
      'A TV ou o recetor recebe o som original, como Dolby, quando o consegue reproduzir';

  @override
  String get playerPassthroughOffLine =>
      'Este dispositivo descodifica o som. Experimente quando não ouvir nada';

  @override
  String get playerPassthroughNightMode =>
      'Não é usada com o modo noturno ativado';

  @override
  String get playerPassthroughAppSound =>
      'Não é usada enquanto a aplicação descodifica o som';

  @override
  String get playerAdvanced => 'Avançado';

  @override
  String get playerToneMapping => 'Mapeamento de tons';

  @override
  String get playerToneMappingNote =>
      'Como um vídeo HDR aparece num ecrã sem HDR. Experimente outro quando os filmes ficarem demasiado escuros ou pálidos.';

  @override
  String get playerDeinterlace => 'Desentrelaçamento';

  @override
  String get playerDeinterlaceNote =>
      'Elimina as linhas finas que as gravações de TV mostram quando algo se move.';

  @override
  String get playerBackgroundAudio => 'Continuar em segundo plano';

  @override
  String get playerBackgroundAudioLine =>
      'Ouve o vídeo ao abrir outra aplicação ou desligar o ecrã';

  @override
  String get settingsCrashNotice => 'O SkyStream fechou inesperadamente.';

  @override
  String settingsCrashNoticeWay(String settings, String section, String page) {
    return 'Relatório em $settings › $section › $page.';
  }

  @override
  String get settingsCrashNoticeShare => 'Partilhar relatório';

  @override
  String get settingsCrashNoticeSave => 'Guardar relatório…';

  @override
  String get settingsResetAlso =>
      'As transferências e as suas credenciais dos serviços de acompanhamento e debrid ficam. As contas de legendas e as suas próprias chaves API são removidas da aplicação.';

  @override
  String get settingsResetConfirm => 'Repor';

  @override
  String get settingsResetClearing => 'A limpar…';

  @override
  String get settingsResetDone =>
      'As definições, os favoritos e o histórico foram limpos.';

  @override
  String get settingsResetRefused =>
      'Não foi possível repor. Nada foi alterado.';

  @override
  String get settingsResetNeedsRoom => 'Pode ser preciso libertar espaço.';

  @override
  String get settingsResetPartly => 'Não foi possível limpar tudo.';

  @override
  String get settingsResetAgain =>
      'Reinicie o SkyStream e tente novamente. Pode ser preciso libertar espaço.';

  @override
  String get settingsFactoryStays =>
      'As transferências concluídas ficam neste dispositivo, mas o SkyStream deixa de as listar. O SkyStream fecha quando terminar. Abra-o de novo para começar do zero.';

  @override
  String get settingsFactorySure => 'Compreendo que isto não pode ser anulado';

  @override
  String get settingsFactoryStopped =>
      'A reposição parou. As transferências por concluir podem ter-se perdido; tudo o resto está como antes. Liberte espaço e tente novamente.';

  @override
  String get settingsFactoryDownloads =>
      'Não foi possível apagar as transferências por concluir.';

  @override
  String get settingsFactoryDownloadsOff =>
      'As transferências voltam a funcionar quando reiniciar o SkyStream.';

  @override
  String get settingsFactorySignIns =>
      'Não foi possível apagar as suas credenciais: o cofre de palavras-passe do sistema está bloqueado ou não responde.';

  @override
  String get settingsFactoryRest => 'Apagar o resto';

  @override
  String get settingsFactoryRefused =>
      'O Android não deixou o SkyStream apagar os próprios dados. Faça-o na página da aplicação nas definições do Android: Armazenamento, depois Limpar dados.';

  @override
  String get settingsFactoryOpenSettings => 'Definições do Android';

  @override
  String get settingsFactoryDone =>
      'Pronto. Abra o SkyStream de novo para começar do zero.';

  @override
  String get settingsFactoryUnfinished =>
      'O SkyStream ainda não conseguiu apagar tudo. Outra aplicação pode ter um ficheiro aberto.';

  @override
  String get settingsResetOnly => 'Repor definições';

  @override
  String get settingsResetOnlyLine =>
      'As suas definições voltam aos valores padrão e as credenciais guardadas com elas são removidas. Tudo o resto fica.';

  @override
  String get settingsSearch => 'Procurar nas definições';

  @override
  String get settingsLogs => 'Registos';

  @override
  String get settingsLogsNote =>
      'O que a aplicação fez recentemente, do mais novo ao mais antigo. O relatório também inclui isto, com as falhas recentes e qual é o dispositivo. Pode conter títulos, sites e nomes de pastas; as palavras-passe e as chaves são retiradas.';

  @override
  String get settingsLogsEmpty => 'Ainda não há nada no registo.';

  @override
  String get settingsReportSaveAs => 'Guardar…';

  @override
  String get settingsReportSave => 'Guardar relatório';

  @override
  String get settingsReportSaveLine =>
      'Como ficheiro de texto em Download/Skystream';

  @override
  String settingsReportSaved(String file) {
    return 'Guardado como $file';
  }

  @override
  String get settingsReportFailed => 'Não foi possível escrever o relatório.';

  @override
  String get settingsReportNotAllowed =>
      'O SkyStream não pode escrever ficheiros aqui. Permita-o nas definições do dispositivo.';

  @override
  String settingsLicenceCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count licenças',
      one: '$count licença',
      zero: '$count licenças',
    );
    return '$_temp0';
  }

  @override
  String get settingsPoweredByFlutter => 'Feito com Flutter';

  @override
  String get settingsLicencesUnread => 'Não foi possível ler as licenças.';

  @override
  String get settingsStorage => 'Armazenamento e reposição';

  @override
  String get settingsCacheNotCleared =>
      'Não foi possível limpar uma parte da cache.';

  @override
  String updateYouHave(String version) {
    return 'Tem a versão $version';
  }

  @override
  String get updateWhatsNew => 'Novidades';

  @override
  String get updateHide => 'Ocultar';

  @override
  String get updateHideLine => 'Voltar oculta isto. A transferência continua.';

  @override
  String updateReady(String version) {
    return 'SkyStream $version está pronto a instalar.';
  }

  @override
  String updateReadyWay(String settings, String about) {
    return 'Instale através de $settings › $about.';
  }

  @override
  String get updateNotAllowed =>
      'O SkyStream ainda não tem permissão para instalar aplicações. Permita-o e tente novamente.';

  @override
  String get updateNotOpened => 'O instalador não abriu. Tente novamente.';

  @override
  String get updateGone =>
      'O ficheiro transferido desapareceu. Transfira-o de novo.';

  @override
  String get updateStopped => 'A transferência parou. Tente novamente.';

  @override
  String get updateNoNetwork =>
      'Não foi possível transferir a atualização: sem rede.';

  @override
  String get updateDamaged => 'O ficheiro chegou danificado. Tente novamente.';

  @override
  String updateNoRoom(String size) {
    return 'Não há espaço suficiente: a atualização precisa de $size.';
  }

  @override
  String get updateNoFile =>
      'Esta versão não tem nenhum ficheiro para o seu dispositivo.';

  @override
  String get updateOpenPage => 'Abrir a página';

  @override
  String updateUpToDate(String when) {
    return 'Atualizado · verificado: $when';
  }

  @override
  String updateIsAvailable(String version) {
    return 'SkyStream $version está disponível';
  }

  @override
  String updateComing(String percent) {
    return 'A transferir · $percent';
  }

  @override
  String get updateReadyLine => 'Pronta a instalar';

  @override
  String get updateChecking => 'A verificar…';

  @override
  String get updateNeverChecked => 'Ainda não verificado';

  @override
  String get updateCheckNoNetwork => 'Falha ao verificar: sem rede';

  @override
  String get updateCheckNoAnswer =>
      'Falha ao verificar: o GitHub não respondeu';

  @override
  String get updateCheckTooMany =>
      'Falha ao verificar: demasiados pedidos. Tente novamente mais tarde.';

  @override
  String get updateCheckUnread =>
      'Falha ao verificar: não foi possível ler a resposta do GitHub';

  @override
  String get providersAllOff => 'Os seus fornecedores estão desativados';

  @override
  String get providersAllOffBody => 'Ative um em Extensões.';

  @override
  String get playerKeepRunningChannel => 'Torrents noutro reprodutor';

  @override
  String get playerKeepRunningTitle => 'O SkyStream continua ativo';

  @override
  String get playerKeepRunningText =>
      'O vídeo do outro reprodutor vem daqui. Parar termina-o lá também.';

  @override
  String get playerKeepRunningStop => 'Parar';

  @override
  String extFaultOtherSystem(String what, String system, String page) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'Este é um complemento do $system. Adicione-o em $page.',
      'other': 'Este é um repositório do $system. Adicione-o em $page.',
    });
    return '$_temp0';
  }

  @override
  String get extHubChecking => 'A verificar…';

  @override
  String extHubCheckingOf(int done, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: 'A verificar $done de $total repositórios…',
      one: 'A verificar $total repositório…',
      zero: 'A verificar $done de $total repositórios…',
    );
    return '$_temp0';
  }

  @override
  String extHubUpdating(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'A atualizar $count fornecedores…',
      one: 'A atualizar $count fornecedor…',
      zero: 'A atualizar $count fornecedores…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOffline => 'Sem ligação · instalados funcionam';

  @override
  String extHubAttention(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count requerem atenção',
      one: '$count requer atenção',
      zero: '$count requerem atenção',
    );
    return '$_temp0';
  }

  @override
  String extHubNotCheckedOne(String name) {
    return 'Falha ao verificar $name';
  }

  @override
  String extHubNotCheckedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Falha ao verificar $count repositórios',
      one: 'Falha ao verificar $count repositório',
      zero: 'Falha ao verificar $count repositórios',
    );
    return '$_temp0';
  }

  @override
  String extHubUpdated(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count atualizações feitas',
      one: '$count atualização feita',
      zero: '$count atualizações feitas',
    );
    return '$_temp0';
  }

  @override
  String get extHubUpToDate => 'Tudo atualizado';

  @override
  String get extHubAutomatic => 'Atualização automática';

  @override
  String get extNotChecked => 'Ainda não verificado';

  @override
  String extChecked(String when) {
    return 'verificado $when';
  }

  @override
  String get extAgoNow => 'agora mesmo';

  @override
  String extAgoMinutes(int count) {
    return 'há $count min';
  }

  @override
  String extAgoHours(int count) {
    return 'há $count h';
  }

  @override
  String extAgoDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'há $count dias',
      one: 'há $count dia',
      zero: 'há $count dias',
    );
    return '$_temp0';
  }

  @override
  String get extRowInstalling => 'A instalar…';

  @override
  String extRowUpdatingTo(String version) {
    return 'A atualizar para $version…';
  }

  @override
  String get extRowUpdating => 'A atualizar…';

  @override
  String get extRowRemoving => 'A remover…';

  @override
  String get extRowLoading => 'A carregar…';

  @override
  String get extRowInstallFailed => 'Falha ao instalar';

  @override
  String extRowUpdateFailedTo(String version) {
    return 'Falha ao atualizar para $version';
  }

  @override
  String get extRowUpdateFailed => 'Falha ao atualizar';

  @override
  String get extRowRemoveFailed => 'Falha ao remover';

  @override
  String extRowUpdatedTo(String version) {
    return 'Atualizado para $version';
  }

  @override
  String get extRowUpdated => 'Atualizado';

  @override
  String get extRowRemoved => 'Removido';

  @override
  String extRowNewer(String version) {
    return 'A versão $version está disponível';
  }

  @override
  String extCheckRunning(String host) {
    return 'A verificar $host…';
  }

  @override
  String extCheckUnreachable(String host) {
    return 'Não foi possível aceder a $host';
  }

  @override
  String extCheckBlocked(String host) {
    return '$host bloqueia esta aplicação';
  }

  @override
  String extCheckElsewhere(String host) {
    return '$host leva a outro site';
  }

  @override
  String extCheckNotCleared(String host) {
    return '$host continua a pedir a verificação';
  }

  @override
  String get extCheckOutdated =>
      'Precisa de um Android System WebView mais recente';

  @override
  String extCheckRefused(String host) {
    return '$host continua a recusar esta aplicação';
  }

  @override
  String extCheckKeepsAsking(String host) {
    return '$host está sempre a pedir a verificação';
  }

  @override
  String get extInstallCopy => 'Instalar esta cópia';

  @override
  String extInstallNamed(String name) {
    return 'Instalar $name';
  }

  @override
  String extInstallCopyNamed(String name) {
    return 'Instalar esta cópia de $name';
  }

  @override
  String get extNotInAnyRepository => 'Em nenhum repositório';

  @override
  String get extBadgeDown => 'Em baixo';

  @override
  String get extBadgeSlow => 'Lento';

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
      other: '$countString fornecedores',
      one: '$countString fornecedor',
      zero: '$countString fornecedores',
    );
    return '$_temp0';
  }

  @override
  String extCountInstalled(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString na aplicação';
  }

  @override
  String extCountNew(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString novidades',
      one: '$countString novidade',
      zero: '$countString novidades',
    );
    return '$_temp0';
  }

  @override
  String get extRepoEmpty => 'Lista vazia';

  @override
  String get extRepoFailed => 'Falha ao carregar';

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
      other: 'A coleção segue $countString repositórios',
      one: 'A coleção segue $countString repositório',
      zero: 'A coleção segue $countString repositórios',
    );
    return '$_temp0';
  }

  @override
  String get extSectionListed => 'Nos repositórios';

  @override
  String extSearchHint(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Procurar em $countString fornecedores',
      one: 'Procurar em $countString fornecedor',
      zero: 'Procurar fornecedores',
    );
    return '$_temp0';
  }

  @override
  String extNoMatch(String query) {
    return 'Nenhum fornecedor corresponde a “$query”';
  }

  @override
  String get extNothingInstalled =>
      'Ainda não há nada instalado. Abra um repositório abaixo para instalar fornecedores.';

  @override
  String get extFirstRunTitle =>
      'Adicione um repositório para ter fornecedores';

  @override
  String get extFirstRunBody =>
      'Os repositórios listam os fornecedores que pode instalar. Cole um endereço ou escreva um código.';

  @override
  String get extAddRepository => 'Adicionar repositório';

  @override
  String get refreshRepository => 'Recarregar';

  @override
  String extensionSystemOff(String system) {
    return '$system está desativado';
  }

  @override
  String extFormSubtitle(String version) {
    return 'Definições · versão $version';
  }

  @override
  String get extFormProviders => 'Fornecedores';

  @override
  String get extFormNoneOn => 'Nenhum dos fornecedores está ativado';

  @override
  String get extFormAddress => 'Endereço do site';

  @override
  String get extFormAddressOwn => 'O da própria extensão';

  @override
  String get extFormAddressOther => 'Outro endereço…';

  @override
  String get extFormNothing => 'Não há nada para configurar aqui.';

  @override
  String get extFormSwitchOn =>
      'Ative a extensão para ver todas as definições.';

  @override
  String get extFormNotRunning =>
      'A extensão não está em execução neste momento';

  @override
  String get extFormReading => 'A ler as definições…';

  @override
  String extFormMissing(String reason) {
    return 'Podem faltar algumas definições: $reason';
  }

  @override
  String get extFormDiscardTitle => 'Rejeitar as alterações?';

  @override
  String get extFormDiscard => 'Rejeitar';

  @override
  String get extFormKeepEditing => 'Continuar a editar';

  @override
  String get extFormNotSaved =>
      'Não foi possível guardar. O que alterou continua aqui. Tente novamente.';

  @override
  String get extFormNoRoom =>
      'Não foi possível guardar: já não há espaço neste dispositivo. O que alterou continua aqui. Liberte espaço e guarde de novo.';

  @override
  String get extFormSaved => 'Definições guardadas';

  @override
  String extFormProvidersOff(int off, int all) {
    String _temp0 = intl.Intl.pluralLogic(
      off,
      locale: localeName,
      other: '$off de $all fornecedores estão desativados',
      one: '$off de $all fornecedores está desativado',
      zero: '$off de $all fornecedores estão desativados',
    );
    return '$_temp0';
  }

  @override
  String extSwapUnknown(String version, String repoName) {
    return 'A versão $version de $repoName será instalada no lugar da cópia que tem e, a partir daí, as atualizações virão só de $repoName.';
  }

  @override
  String extSwapKeeps(String repoName) {
    return 'O que configurou nesta extensão, incluindo palavras-passe, fica com a cópia que tem agora e regressa se voltar a ela. A nova cópia começa do zero. Instale-a só se confiar em $repoName.';
  }

  @override
  String playerGoOnFrom(String time) {
    return 'Continuar em $time';
  }

  @override
  String playerGoOnFromOtherDevice(String time) {
    return 'Continuar em $time, onde parou noutro dispositivo';
  }

  @override
  String extInstallFrom(String name) {
    return 'Instalar de $name';
  }

  @override
  String get extDetailUpdatesFrom => 'Atualizações de';

  @override
  String get extDetailAlsoIn => 'Também em';

  @override
  String extDetailVersionNewer(String version, String newer) {
    return '$version ($newer disponível)';
  }

  @override
  String get extDetailAuthors => 'Autores';

  @override
  String get extDetailLanguages => 'Idiomas';

  @override
  String get extDetailTypes => 'Tipos';

  @override
  String get extDetailSize => 'Tamanho';

  @override
  String get extDetailPackage => 'ID do pacote';

  @override
  String get extDetailUnlisted =>
      'Continua a funcionar, mas já não recebe atualizações';

  @override
  String extDetailUndo(String name) {
    return 'Para anular, instale novamente de $name';
  }

  @override
  String extRemoveBody(String name) {
    return 'Os favoritos de $name ficam. O que configurou nesta extensão, incluindo palavras-passe, fica neste dispositivo até o apagar.';
  }

  @override
  String get extForget => 'Apagar as definições';

  @override
  String extForgetTitle(String name) {
    return 'Apagar as definições de $name?';
  }

  @override
  String get extForgetBody =>
      'Tudo o que esta extensão guardou neste dispositivo é apagado, incluindo palavras-passe. Se a instalar de novo, começa do zero.';

  @override
  String extForgotten(String name) {
    return 'Definições de $name apagadas';
  }

  @override
  String extToastInstalled(String name) {
    return 'Instalado: $name';
  }

  @override
  String extToastUpdated(String name) {
    return 'Atualizado: $name';
  }

  @override
  String extToastInstallFailed(String name) {
    return 'Não foi possível instalar $name';
  }

  @override
  String extToastUpdateFailed(String name) {
    return 'Não foi possível atualizar $name';
  }

  @override
  String extToastRemoveFailed(String name) {
    return 'Não foi possível remover $name';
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
          'Isto remove o repositório e os $countString fornecedores instalados a partir dele.',
      one:
          'Isto remove o repositório e $countString fornecedor instalado a partir dele.',
      zero:
          'Isto remove o repositório e os $countString fornecedores instalados a partir dele.',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveRepoOnly => 'Isto remove o repositório.';

  @override
  String get extRemoveRepoNothing => 'Nada foi instalado a partir dele.';

  @override
  String extRemoveRepoMoves(int count, String name) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$countString fornecedores ficam e recebem as atualizações de $name.',
      one: '$countString fornecedor fica e recebe as atualizações de $name.',
      zero:
          '$countString fornecedores ficam e recebem as atualizações de $name.',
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
          '$countString fornecedores ficam, mas já não recebem atualizações.',
      one: '$countString fornecedor fica, mas já não recebe atualizações.',
      zero: '$countString fornecedores ficam, mas já não recebem atualizações.',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveRepoSettings =>
      'As definições do que for removido, incluindo palavras-passe, ficam neste dispositivo.';

  @override
  String extRemoveRepoUnfollows(String name) {
    return 'A coleção $name deixa de ser seguida.';
  }

  @override
  String get extRemoveRepoChanged => 'Algo mudou entretanto.';

  @override
  String extSwapRemoved(String version, String repoName) {
    return 'A versão $version de $repoName será instalada e, a partir daí, as atualizações virão só de $repoName.';
  }

  @override
  String extSwapLeft(String repoName) {
    return 'O que a cópia removida deixou neste dispositivo, incluindo palavras-passe, continua a ser só dela, e a nova cópia não o pode ler. Instale-a só se confiar em $repoName.';
  }

  @override
  String get debrid => 'Debrid';

  @override
  String get debridAbout =>
      'Reproduz torrents através do seu serviço debrid, como links diretos.';

  @override
  String get debridNotPremium => 'Não é uma conta premium';

  @override
  String debridCodeRefused(String service) {
    return '$service já não aceita o código';
  }

  @override
  String get debridCodeUnread => 'O código guardado não pode ser lido agora';

  @override
  String get debridStoreUnread =>
      'O armazenamento protegido não pode ser lido agora';

  @override
  String get debridService => 'Serviço';

  @override
  String get debridCode => 'Código';

  @override
  String get debridShowCode => 'Mostrar código';

  @override
  String debridCodeFrom(String page) {
    return 'Copie-o de $page.';
  }

  @override
  String debridCodeNeeded(String service) {
    return 'Introduza o seu código do $service.';
  }

  @override
  String debridCodeNeededUnread(String service) {
    return 'Introduza o seu código do $service. Se já houver um guardado, não pode ser lido agora.';
  }

  @override
  String get debridCodeSaved => 'Há um código guardado.';

  @override
  String get debridReplace => 'Substituir';

  @override
  String debridCodeWrong(String service) {
    return '$service diz que este código está errado. Copie-o de novo da página da sua conta.';
  }

  @override
  String debridNoAnswer(String service) {
    return '$service não respondeu a tempo.';
  }

  @override
  String get debridOffline => 'Parece que está sem ligação.';

  @override
  String debridTrouble(String service) {
    return '$service está com problemas neste momento.';
  }

  @override
  String debridTooMany(String service) {
    return '$service recebeu demasiados pedidos. Aguarde um minuto.';
  }

  @override
  String debridBlocked(String service) {
    return '$service recusa esta rede. O motivo pode ser uma VPN ou o seu operador de Internet.';
  }

  @override
  String debridLocked(String service) {
    return '$service bloqueou esta conta.';
  }

  @override
  String debridSays(String service, String message) {
    return '$service diz: $message';
  }

  @override
  String debridAnswerUnread(String service) {
    return '$service deu uma resposta que o SkyStream não consegue ler. Tente novamente mais tarde.';
  }

  @override
  String get debridNotSaved =>
      'Não foi possível guardar o código. O disco está cheio?';

  @override
  String get debridNotDeleted =>
      'Não foi possível apagar o código. O disco está cheio?';

  @override
  String get debridCodeUnreadNote =>
      'O código guardado não pode ser lido agora. Entretanto, o debrid fica desativado.';

  @override
  String get debridStoreUnreadNote =>
      'O armazenamento protegido não pode ser lido agora. Entretanto, um código guardado nele não funciona.';

  @override
  String get debridDisconnectBody =>
      'O código guardado será apagado. Para ligar de novo, terá de o introduzir novamente.';

  @override
  String get libraryReasonDebridSignIn => 'Inicie sessão no seu serviço debrid';

  @override
  String get libraryReasonDebridAccount =>
      'A sua conta debrid não aceita mais nada agora';

  @override
  String get libraryReasonDebridFetch =>
      'O seu serviço debrid não conseguiu obter o ficheiro';

  @override
  String get libraryDebridFetches =>
      'O seu serviço debrid está a obter o ficheiro';

  @override
  String get libraryNoticeOpen => 'Abra o SkyStream para continuar.';

  @override
  String libraryNoticeCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString transferências',
      one: '$countString transferência',
      zero: '$countString transferências',
    );
    return '$_temp0';
  }

  @override
  String libraryNoticeFinishedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count transferências concluídas',
      one: '$count transferência concluída',
      zero: '$count transferências concluídas',
    );
    return '$_temp0';
  }

  @override
  String libraryNoticeStoppedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count transferências paradas',
      one: '$count transferência parada',
      zero: '$count transferências paradas',
    );
    return '$_temp0';
  }

  @override
  String get libraryNoticeNoMemory =>
      'À espera que este dispositivo tenha mais memória RAM livre';

  @override
  String extInstallAll(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Instalar tudo ($countString)';
  }

  @override
  String get extAllInstalled => 'Tudo instalado';

  @override
  String get extStop => 'Parar';

  @override
  String extInstallingOf(int at, int total) {
    final intl.NumberFormat atNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String atString = atNumberFormat.format(at);
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return 'A instalar $atString de $totalString…';
  }

  @override
  String extCountFailed(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString falharam',
      one: '$countString falhou',
      zero: '$countString falharam',
    );
    return '$_temp0';
  }

  @override
  String get extInstallStopped => 'Interrompido';

  @override
  String extCountElsewhere(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString vêm de outro repositório',
      one: '$countString vem de outro repositório',
      zero: '$countString vêm de outro repositório',
    );
    return '$_temp0';
  }

  @override
  String extInstalledFrom(String name) {
    return 'Veio de $name';
  }

  @override
  String get extStopFollowing => 'Deixar de seguir';

  @override
  String extStopFollowingAsk(String name) {
    return 'Deixar de seguir $name?';
  }

  @override
  String get extStopFollowingBody =>
      'Os repositórios da coleção ficam, com as respetivas extensões. Os novos que entrarem nela já não serão adicionados.';

  @override
  String get extCollectionBrought => 'Trouxe estes repositórios';

  @override
  String extCollectionMissing(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'A coleção lista mais $count que não estão aqui.',
      one: 'A coleção lista mais $count que não está aqui.',
      zero: 'A coleção lista mais $count que não estão aqui.',
    );
    return '$_temp0';
  }

  @override
  String get extCollectionBroughtNone =>
      'Nenhum dos repositórios da coleção está aqui.';

  @override
  String get extAddHelp => 'Cole um endereço ou escreva um código.';

  @override
  String get extAddField => 'Endereço ou código do repositório';

  @override
  String get extAddPaste => 'Colar';

  @override
  String get extAddNothingToPaste => 'Não há texto para colar';

  @override
  String get extAddAdd => 'Adicionar';

  @override
  String get extAddAdding => 'A adicionar…';

  @override
  String extAddReading(int done, int total) {
    return '$done de $total repositórios…';
  }

  @override
  String extAddOpenPage(String page) {
    return 'Abrir $page';
  }

  @override
  String extAddAdded(String name, String what) {
    return '$name adicionado · $what';
  }

  @override
  String extAddAddedNamed(String name) {
    return '$name adicionado';
  }

  @override
  String extAddFollowed(int count, String name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count repositórios de $name adicionados',
      one: '$count repositório de $name adicionado',
      zero: '$count repositórios de $name adicionados',
    );
    return '$_temp0';
  }

  @override
  String extAddFollowedSome(int count, int total, String name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count de $total repositórios de $name adicionados',
      one: '$count de $total repositórios de $name adicionado',
      zero: '$count de $total repositórios de $name adicionados',
    );
    return '$_temp0';
  }

  @override
  String extAddAlready(String name) {
    return 'Já foi adicionado · $name';
  }

  @override
  String get extSettingsNeedsAttention => 'Definições, requer atenção';

  @override
  String extNewsUpdatedOne(String name) {
    return 'Atualizado: $name';
  }

  @override
  String extNewsUpdatedTwo(String first, String second) {
    return 'Atualizados: $first e $second';
  }

  @override
  String extNewsUpdated(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count fornecedores atualizados',
      one: '$count fornecedor atualizado',
      zero: '$count fornecedores atualizados',
    );
    return '$_temp0';
  }

  @override
  String extNewsFreshOne(String name) {
    return 'Novo fornecedor: $name';
  }

  @override
  String extNewsFreshTwo(String first, String second) {
    return 'Novos fornecedores: $first e $second';
  }

  @override
  String extNewsFresh(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count novos fornecedores',
      one: '$count novo fornecedor',
      zero: '$count novos fornecedores',
    );
    return '$_temp0';
  }

  @override
  String extNewsUpdatedExtensions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count extensões atualizadas',
      one: '$count extensão atualizada',
      zero: '$count extensões atualizadas',
    );
    return '$_temp0';
  }

  @override
  String extNewsFreshOneExtension(String name) {
    return 'Nova extensão: $name';
  }

  @override
  String extNewsFreshTwoExtensions(String first, String second) {
    return 'Novas extensões: $first e $second';
  }

  @override
  String extNewsFreshExtensions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count novas extensões',
      one: '$count nova extensão',
      zero: '$count novas extensões',
    );
    return '$_temp0';
  }

  @override
  String extSwapMayKeep(String repoName) {
    return 'Não se sabe de que repositório são as definições desta extensão, por isso a nova cópia pode lê-las, incluindo palavras-passe. Instale-a só se confiar em $repoName.';
  }

  @override
  String extSwapGets(String repoName) {
    return 'O que configurou nesta extensão, incluindo palavras-passe, era para a cópia de $repoName, por isso a nova cópia recebe-o. Instale-a só se confiar em $repoName.';
  }

  @override
  String extSwapKeepsFor(String source, String repoName) {
    return 'O que configurou nesta extensão, incluindo palavras-passe, fica guardado para a cópia de $source. A nova cópia não o pode ler. Instale-a só se confiar em $repoName.';
  }

  @override
  String extSwapGoesBack(String repoName) {
    return 'O que configurou nesta extensão, incluindo palavras-passe, fica com a cópia que tem agora. A nova cópia recebe de volta o que tinha configurado quando era de $repoName. Instale-a só se confiar em $repoName.';
  }

  @override
  String extKeptFrom(String source) {
    return 'As definições de $source foram guardadas. Esta cópia não as pode ler.';
  }

  @override
  String get extKeptOld =>
      'Há definições anteriores guardadas, mas não se sabe de que repositório são. Esta cópia não as pode ler.';

  @override
  String get extKeptUse => 'Usar aqui';

  @override
  String extKeptUseFrom(String source) {
    return 'Usar definições de $source';
  }

  @override
  String get extKeptUseOld => 'Usar definições anteriores';

  @override
  String extKeptTitle(String name) {
    return 'Usar estas definições de $name aqui?';
  }

  @override
  String extKeptBody(String name, String source, String repoName) {
    return 'Se as usar, esta cópia de $name poderá ler o que configurou para $source, incluindo palavras-passe, e o que configurou nesta cópia será apagado. Faça-o só se confiar em $repoName.';
  }

  @override
  String extKeptBodyOld(String name, String repoName) {
    return 'Não se sabe de que repositório são estas definições. Se as usar, esta cópia de $name poderá lê-las, incluindo palavras-passe, e o que configurou nesta cópia será apagado. Faça-o só se confiar em $repoName.';
  }

  @override
  String extKeptUsed(String name) {
    return '$name usa agora essas definições';
  }

  @override
  String get titleChannelDetails => 'Detalhes do canal';

  @override
  String playerQualityLowered(String quality, String better) {
    return 'Agora em $quality. $better é demasiado pesado para este dispositivo.';
  }

  @override
  String get titleDownloadByDebrid =>
      'O seu serviço debrid vai obter o ficheiro';

  @override
  String get titleDownloadAllByDebrid =>
      'O seu serviço debrid vai obter estes episódios';

  @override
  String titleDebridRefused(String service) {
    return '$service recusa o código';
  }

  @override
  String titleDebridRefusedWay(
    String settings,
    String accounts,
    String debrid,
  ) {
    return 'Introduza-o de novo em $settings › $accounts › $debrid.';
  }

  @override
  String extRowMoved(String name) {
    return 'As atualizações vêm agora de $name';
  }

  @override
  String get extAboutProvider => 'Sobre este fornecedor';

  @override
  String extHubPaused(String system) {
    return '$system desativado · sem atualizações';
  }

  @override
  String get extNuvioSwitch => 'Scrapers do Nuvio';

  @override
  String get extNuvioOn =>
      'Encontram fontes para filmes e séries, a par das suas outras extensões.';

  @override
  String get extNuvioOff =>
      'Desativado: nenhum scraper é consultado. Nada é removido.';

  @override
  String get extLeftForgetOne => 'Apagar definições';

  @override
  String get extLeftForget => 'Apagar definições';

  @override
  String extLeftBehind(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString fornecedores deixaram definições',
      one: '$countString fornecedor deixou definições',
      zero: '$countString fornecedores deixaram definições',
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
      other: '$countString deixaram definições',
      one: '$countString deixou definições',
      zero: '$countString deixaram definições',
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
      other: 'Apagar as definições de $countString fornecedores?',
      one: 'Apagar as definições de $countString fornecedor?',
      zero: 'Apagar as definições de $countString fornecedores?',
    );
    return '$_temp0';
  }

  @override
  String get extLeftBody =>
      'As palavras-passe também são apagadas. Não é possível anular.';

  @override
  String extLeftForgotten(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Definições de $countString fornecedores apagadas',
      one: 'Definições de $countString fornecedor apagadas',
      zero: 'Definições de $countString fornecedores apagadas',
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
          'Não foi possível apagar as definições de $countString fornecedores',
      one: 'Não foi possível apagar as definições de $countString fornecedor',
      zero:
          'Não foi possível apagar as definições de $countString fornecedores',
    );
    return '$_temp0';
  }

  @override
  String get extLeftNone => 'Já não há definições para apagar';

  @override
  String extHubUpdatingExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'A atualizar $countString extensões…',
      one: 'A atualizar $countString extensão…',
      zero: 'A atualizar $countString extensões…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineExtensions => 'Sem ligação · instaladas funcionam';

  @override
  String get extHubAutomaticExtensions => 'Atualização automática';

  @override
  String extCountExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString extensões',
      one: '$countString extensão',
      zero: '$countString extensões',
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
      other: 'Procurar em $countString extensões',
      one: 'Procurar em $countString extensão',
      zero: 'Procurar extensões',
    );
    return '$_temp0';
  }

  @override
  String extNoMatchExtensions(String query) {
    return 'Nenhuma extensão corresponde a “$query”';
  }

  @override
  String get extNothingInstalledExtensions =>
      'Ainda não há nada instalado. Abra um repositório abaixo para instalar extensões.';

  @override
  String get extFirstRunExtensionsTitle =>
      'Adicione um repositório para ter extensões';

  @override
  String get extFirstRunExtensionsBody =>
      'Os repositórios listam as extensões que pode instalar. Cole um endereço ou escreva um código.';

  @override
  String extRemoveRepoGoesExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Isto remove o repositório e as $countString extensões instaladas a partir dele.',
      one:
          'Isto remove o repositório e $countString extensão instalada a partir dele.',
      zero:
          'Isto remove o repositório e as $countString extensões instaladas a partir dele.',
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
      other: '$countString extensões ficam, mas já não recebem atualizações.',
      one: '$countString extensão fica, mas já não recebe atualizações.',
      zero: '$countString extensões ficam, mas já não recebem atualizações.',
    );
    return '$_temp0';
  }

  @override
  String get extAboutExtension => 'Sobre esta extensão';

  @override
  String get extAboutScraper => 'Sobre este scraper';

  @override
  String extRemoveBodyBookmarks(String name) {
    return 'Os favoritos de $name ficam.';
  }

  @override
  String get extAddHelpLink =>
      'Cole um endereço ou um link cloudstreamrepo://, ou escreva um código.';

  @override
  String get extAddsRepositories => 'Serve para adicionar repositórios';

  @override
  String extNamesAndMore(String names, int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$names e mais $countString';
  }

  @override
  String extRowNewerPaused(String version, String system) {
    return 'A versão $version está pronta. É instalada quando $system estiver ativado.';
  }

  @override
  String extAddedBy(String name) {
    return 'Adicionado por $name';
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

    return 'Suporte ($countString)';
  }

  @override
  String get extWindowOpening => 'A abrir as definições…';

  @override
  String get extWindowOpeningMessages => 'A abrir as mensagens…';

  @override
  String get extWindowNone => 'Já não há uma janela de definições';

  @override
  String get extWindowNoMessages => 'Já não há mensagens';

  @override
  String get extWindowNotOpened => 'Não foi possível abrir a janela';

  @override
  String get extWindowApplying => 'A aplicar as definições…';

  @override
  String get extWindowApplied => 'Definições aplicadas';

  @override
  String get extWindowNotApplied =>
      'Guardado, mas a extensão não carrega agora';

  @override
  String get extWindowStopped => 'A janela parou';

  @override
  String extWhy(String what, String why) {
    return '$what: $why';
  }

  @override
  String get libraryOnlyOneHere =>
      'Este dispositivo tem pouca memória RAM e usa só uma';

  @override
  String get extFormPassword => 'Há uma palavra-passe guardada';

  @override
  String get extFormPasswordShut =>
      'Há uma palavra-passe guardada, mas não pode ser lida agora';

  @override
  String get extFormPasswordLost =>
      'A palavra-passe guardada já não pode ser lida';

  @override
  String get extFormPasswordReplace => 'Substituir';

  @override
  String get extFormPasswordRemove => 'Remover';

  @override
  String get extFormPasswordGoes => 'Será removida quando guardar';

  @override
  String get extFormPasswordEmpty =>
      'Deixe o campo vazio para manter a palavra-passe guardada.';

  @override
  String get extFormNoNumber => 'Isto não é um número';

  @override
  String get extFormNotChosen => 'Não escolhido';

  @override
  String get extFormDefaults => 'Usar os valores padrão';

  @override
  String get extFormShut =>
      'A palavra-passe guardada não pode ser lida agora, porque o armazenamento protegido deste dispositivo não responde. Entretanto, este scraper não é executado.';

  @override
  String get extFormLost =>
      'Algumas das definições guardadas já não podem ser lidas neste dispositivo. Este scraper não é executado até as introduzir de novo e guardar.';

  @override
  String get extFormKeyShut =>
      'Não foi possível guardar: o armazenamento protegido deste dispositivo não responde. O que alterou continua aqui. Tente novamente ou escolha “Guardar mesmo assim”: nesse caso, terá de introduzir de novo todas as outras palavras-passe que guardou para scrapers.';

  @override
  String get extFormUnread =>
      'As definições guardadas não podem ser lidas agora. Foram mantidas.';

  @override
  String extFormNoFields(String reason) {
    return '$reason. As definições guardadas foram mantidas.';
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
      zero: '$countString scrapers',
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
      other: '$countString ativados',
      one: '$countString ativado',
      zero: '$countString ativados',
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
      other: '$countString removidos',
      one: '$countString removido',
      zero: '$countString removidos',
    );
    return '$_temp0';
  }

  @override
  String get extNotCheckedNow => 'não verificado';

  @override
  String extSearchHintScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Procurar em $countString scrapers',
      one: 'Procurar em $countString scraper',
      zero: 'Procurar scrapers',
    );
    return '$_temp0';
  }

  @override
  String extNoMatchScrapers(String query) {
    return 'Nenhum scraper corresponde a “$query”';
  }

  @override
  String get extNothingOn =>
      'Nenhum scraper está ativado. Abra um repositório abaixo para ativar alguns.';

  @override
  String get extFirstRunScrapersTitle =>
      'Adicione um repositório para ter scrapers';

  @override
  String get extFirstRunScrapersBody =>
      'Os repositórios listam os scrapers que pode ativar. Cole o endereço de um deles.';

  @override
  String extHubUpdatingScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'A atualizar $countString scrapers…',
      one: 'A atualizar $countString scraper…',
      zero: 'A atualizar $countString scrapers…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineScrapers => 'Sem ligação · scrapers inalterados';

  @override
  String get extHubAutomaticScrapers => 'Atualização automática';

  @override
  String get extTest => 'Testar';

  @override
  String get extTesting => 'A testar…';

  @override
  String extTestSources(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString fontes',
      one: '$countString fonte',
      zero: '$countString fontes',
    );
    return '$_temp0';
  }

  @override
  String extTestHeight(String height) {
    return 'até ${height}p';
  }

  @override
  String get extTestNone => 'Sem fontes para o título de teste';

  @override
  String get extTestNoneWhy =>
      'Um scraper de um site pequeno ou regional pode simplesmente não ter esse título';

  @override
  String get extTestFailed => 'O teste falhou';

  @override
  String extTestFailedWhy(String reason) {
    return 'O teste falhou: $reason';
  }

  @override
  String get extPasswordMissing => 'Falta a palavra-passe';

  @override
  String get extPasswordMissingWhy =>
      'Este dispositivo não consegue ler a palavra-passe que foi guardada. Introduza-a de novo nas definições do scraper.';

  @override
  String extLeftOut(String name) {
    return 'Não funciona em conjunto com $name';
  }

  @override
  String get extLeftOutWhy =>
      'Só um dos dois pode estar ativado. Para usar este, o outro tem de estar desativado';

  @override
  String get extBadgeOffByDefault => 'Desativado por padrão';

  @override
  String get extBadgeLimited => 'Limitado';

  @override
  String get extBadgeNotHere => 'Não é para este dispositivo';

  @override
  String get extMarkOffByDefault => 'O autor deixa-o desativado até o ativar';

  @override
  String get extMarkLimited => 'Segundo o autor, encontra poucas fontes';

  @override
  String get extMarkNotHere =>
      'Foi criado para outros tipos de dispositivo, por isso não pode ser ativado aqui';

  @override
  String get extDetailFormats => 'Formatos';

  @override
  String get extTurnAllOn => 'Ativar todos';

  @override
  String get extTurnAllOff => 'Desativar todos';

  @override
  String extTurnedOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString scrapers ativados',
      one: '$countString scraper ativado',
      zero: 'Já estavam todos ativados',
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
      other: '$countString scrapers desativados',
      one: '$countString scraper desativado',
      zero: 'Já estavam todos desativados',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveScrapers =>
      'Os scrapers dele saem deste dispositivo, com as definições e as palavras-passe. Ficam as definições que um scraper de outro repositório também usa.';

  @override
  String extRemoveScrapersOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString dos scrapers deste repositório estão ativados.',
      one: '$countString dos scrapers deste repositório está ativado.',
      zero: 'Nenhum dos scrapers deste repositório está ativado.',
    );
    return '$_temp0';
  }

  @override
  String get extAddHelpAddress =>
      'Cole o endereço do manifesto de um repositório do Nuvio.';

  @override
  String get extAddFieldAddress => 'Endereço do repositório';

  @override
  String get libraryFolderLost =>
      'Será guardado nos ficheiros do próprio SkyStream. A aplicação já não pode usar a sua pasta de transferências anterior.';

  @override
  String migrationPartFailed(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'Não foi possível trazer as suas definições.',
      'secrets': 'Não foi possível trazer as suas credenciais.',
      'history': 'Não foi possível trazer o seu histórico de visualização.',
      'library': 'Não foi possível trazer os seus favoritos.',
      'downloads': 'Não foi possível trazer as suas transferências.',
      'extensionData':
          'Não foi possível trazer o que as suas extensões tinham guardado.',
      'extensions': 'Não foi possível trazer as suas extensões.',
      'other': 'Não foi possível trazer uma parte da sua biblioteca.',
    });
    return '$_temp0';
  }

  @override
  String get migrationPartHint =>
      'Tente novamente ou salte esta parte. Continua neste dispositivo.';

  @override
  String migrationStoppedAt(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'Parou nas suas definições.',
      'secrets': 'Parou nas suas credenciais.',
      'history': 'Parou no seu histórico de visualização.',
      'library': 'Parou nos seus favoritos.',
      'downloads': 'Parou nas suas transferências.',
      'extensionData': 'Parou no que as suas extensões tinham guardado.',
      'extensions': 'Parou nas suas extensões.',
      'other': 'Parou numa parte da sua biblioteca.',
    });
    return '$_temp0 Tente novamente ou salte esta parte. Continua neste dispositivo.';
  }

  @override
  String get migrationStoppedAgain =>
      'Tente novamente ou salte o resto. Continua neste dispositivo.';

  @override
  String get migrationNoRoom => 'Já não há espaço neste dispositivo.';

  @override
  String get migrationNoRoomHint =>
      'Liberte espaço e tente novamente. Ou abra já o SkyStream, que tenta de novo no próximo arranque.';

  @override
  String get migrationNoRoomOnly => 'Liberte espaço e tente novamente.';

  @override
  String get migrationNotRead =>
      'A atualização da sua biblioteca não terminou.';

  @override
  String get migrationNotReadHint =>
      'Tente novamente. Ou abra já o SkyStream, que tenta de novo no próximo arranque.';

  @override
  String get migrationTryAgain => 'Repetir';

  @override
  String get migrationContinue => 'Saltar parte';

  @override
  String get migrationContinueRest => 'Saltar o resto';

  @override
  String get migrationNotNow => 'Agora não';

  @override
  String get importNewsTitle => 'Nem tudo veio da versão antiga';

  @override
  String importNewsPart(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'Definições',
      'secrets': 'Credenciais',
      'history': 'Histórico de visualização',
      'library': 'Favoritos',
      'downloads': 'Transferências',
      'extensionData': 'O que as extensões tinham guardado',
      'extensions': 'Extensões',
      'other': 'Uma parte da sua biblioteca',
    });
    return '$_temp0';
  }

  @override
  String importNewsStays(String settings, String app) {
    return 'Os dados da versão antiga continuam neste dispositivo. Tente de novo agora ou mais tarde em $settings › $app.';
  }

  @override
  String importNewsExtensions(int count, String settings) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count extensões têm de ser instaladas de novo',
      one: '$count extensão tem de ser instalada de novo',
      zero: '$count extensões têm de ser instaladas de novo',
    );
    return '$_temp0 através de $settings.';
  }

  @override
  String importNewsSignIns(String settings, String accounts) {
    return 'Se usava serviços de acompanhamento, inicie sessão neles de novo em $settings › $accounts.';
  }

  @override
  String get homeNoPageBody =>
      'As suas extensões não têm uma página para o Início. Encontre títulos em Explorar ou em Procurar.';

  @override
  String get extAddonsTitle => 'Os seus complementos';

  @override
  String get extAddonsOrder =>
      'Consultados por esta ordem. Os detalhes de um título vêm do primeiro que os tiver.';

  @override
  String get extAddonsNone =>
      'Ainda sem complementos. Adicione um pelo endereço ou escolha um abaixo.';

  @override
  String get extAddonLink => 'Link do complemento';

  @override
  String get extAddonHelp =>
      'Cole o endereço de um complemento ou o respetivo link stremio://. Depois de configurar um no site dele, copie o link do botão “Install”.';

  @override
  String get extAddonCatalogs => 'Catálogos';

  @override
  String extAddonAnswered(String when) {
    return 'Respondeu $when';
  }

  @override
  String extAddonNoAnswer(String when, String reason) {
    return 'Falhou $when: $reason';
  }

  @override
  String get extAddonNeedsSetup => 'Não configurado';

  @override
  String get extAddonOffHelps =>
      'Desativado. Ainda fornece detalhes e pesquisa a outros complementos.';

  @override
  String get extAddonSetUp => 'Configurar';

  @override
  String extAddonSetUpNamed(String name) {
    return 'Configurar $name';
  }

  @override
  String extAddonSetUpElsewhere(String host) {
    return 'Configure-o em $host, num telemóvel ou computador, e depois adicione o link que receber.';
  }

  @override
  String get extAddonConfigure => 'Configurar no navegador';

  @override
  String get extAddonAgain => 'Adicionar de novo';

  @override
  String extAddonAgainNamed(String name) {
    return 'Adicionar $name de novo';
  }

  @override
  String extAddonPriority(int place, int count) {
    return 'Prioridade $place de $count';
  }

  @override
  String get extAddonMoveUp => 'Mover para cima';

  @override
  String get extAddonMoveDown => 'Mover para baixo';

  @override
  String get extAddonCheck => 'Verificar este complemento';

  @override
  String get extAddonHelps => 'Ajudar outros complementos';

  @override
  String get extAddonHelpsLine =>
      'Fornece detalhes e pesquisa quando outros complementos não os têm. Sem isto, alguns títulos não abrem.';

  @override
  String get extAddonRemoveBody =>
      'Os catálogos e as fontes dele saem. Os títulos que guardou dele ficam e abrem se outro complemento os tiver.';

  @override
  String get extAddonRemoveHelps =>
      'Ainda fornece detalhes e pesquisa a outros complementos.';

  @override
  String extAddonReplaced(String name) {
    return '$name atualizado. A nova configuração substituiu a antiga.';
  }

  @override
  String get extAddonServer => 'Servidor';

  @override
  String get extAddonGives => 'O que oferece';

  @override
  String get extAddonAbout => 'Sobre este complemento';

  @override
  String extAddonSearchHint(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Procurar em $count complementos',
      one: 'Procurar em $count complemento',
      zero: 'Procurar um complemento',
    );
    return '$_temp0';
  }

  @override
  String extAddonNoMatch(String query) {
    return 'Nenhum complemento corresponde a “$query”';
  }

  @override
  String get extAboutCinemeta =>
      'As listas de filmes e séries do próprio Stremio, com detalhes';

  @override
  String get extAboutOpenSubtitles => 'Legendas em muitos idiomas';

  @override
  String get extDiscoverTitle => 'Descobrir';

  @override
  String extDiscoverFailed(String reason) {
    return 'A lista Descobrir não carregou: $reason';
  }

  @override
  String get extDiscoverEmpty => 'A lista do Stremio está vazia de momento.';

  @override
  String get extDiscoverOffline =>
      'Está sem ligação. Tente novamente quando a tiver.';

  @override
  String get extDiscoverUnread =>
      'Não foi possível ler a lista do Stremio. Tente novamente mais tarde.';

  @override
  String extHubCheckingAddons(int done, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: 'A verificar $done de $total complementos…',
      one: 'A verificar $total complemento…',
      zero: 'A verificar $done de $total complementos…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineAddons => 'Sem ligação · precisam dela';

  @override
  String extHubNotCheckedAddons(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Falha ao verificar $count complementos',
      one: 'Falha ao verificar $count complemento',
      zero: 'Falha ao verificar $count complementos',
    );
    return '$_temp0';
  }

  @override
  String get extHubAutomaticAddons => 'Atualização automática';

  @override
  String get extUpdateWebView => 'Atualizar WebView';

  @override
  String get libraryAllDownloads => 'Todas as transferências';

  @override
  String extHomeShows(String name) {
    return 'O Início mostra agora $name';
  }

  @override
  String get extAddonOnExplore => 'Os catálogos dele estão em Explorar';

  @override
  String get extensionPageAsks => 'Uma página web';

  @override
  String get extListInstalled => 'Tudo o que está instalado';

  @override
  String get extReposInUse => 'Em utilização';

  @override
  String get extReposMore => 'Outros repositórios';

  @override
  String extSearchRepositories(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Procurar em $countString repositórios',
      one: 'Procurar em $countString repositório',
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

    return 'Ativados: $countString de $totalString';
  }

  @override
  String playerSubtitleKeyRefused(
    String service,
    String settings,
    String accounts,
  ) {
    return '$service não aceita a sua chave. Introduza-a de novo em $settings › $accounts.';
  }

  @override
  String playerSubtitleSignInRefused(
    String service,
    String settings,
    String accounts,
  ) {
    return '$service não aceita o seu nome ou a sua palavra-passe. Introduza-os de novo em $settings › $accounts.';
  }

  @override
  String get extReposFollowed => 'Listas seguidas';

  @override
  String playerQualityLoweredSlow(String quality, String better) {
    return 'Agora em $quality. A ligação é demasiado lenta para $better.';
  }

  @override
  String playerSourceChangedSlow(String source, String before) {
    return 'Agora a partir de $source. $before demorava demasiado a carregar.';
  }

  @override
  String playerTooSlowOffer(String options, String tab) {
    return 'Esta fonte carrega demasiado devagar. Outras: $options › $tab';
  }

  @override
  String playOnDevice(String name) {
    return 'Reproduzir em $name';
  }

  @override
  String playOnSent(String name) {
    return 'Enviado para $name';
  }

  @override
  String playOnNotReached(String name) {
    return '$name não responde. Abra lá o SkyStream; ambos têm de estar na mesma rede Wi-Fi.';
  }

  @override
  String playOnRefused(String name) {
    return '$name não conseguiu abrir este título.';
  }

  @override
  String get phoneRemote => 'Telemóvel como comando';

  @override
  String get phoneRemoteLineHere =>
      'Use um telemóvel para comandar o SkyStream aqui';

  @override
  String get phoneRemoteLinePhone =>
      'Comande o SkyStream na TV ou no computador';

  @override
  String get remoteAllow => 'Permitir que telemóveis comandem o SkyStream';

  @override
  String get remoteAllowLine => 'Pela rede doméstica, sem internet';

  @override
  String get remoteStepNetwork => 'Ligue o telemóvel à mesma rede doméstica.';

  @override
  String remoteStepOpen(String settings, String page) {
    return 'No telemóvel, abra o SkyStream e vá a $settings › $page.';
  }

  @override
  String remoteStepChoose(String name) {
    return 'Escolha lá $name e escreva este código:';
  }

  @override
  String get remoteScan => 'Ou leia este código QR com a câmara do telemóvel.';

  @override
  String get remoteQrCode => 'Código QR para ligar um telemóvel';

  @override
  String remoteAddressHere(String address) {
    return 'O telemóvel não o encontra? Escreva lá este endereço: $address';
  }

  @override
  String get remoteCodeSpent => 'Foram recebidos demasiados códigos errados.';

  @override
  String get remotePhones => 'Telemóveis';

  @override
  String get remotePhoneUnnamed => 'Um telemóvel';

  @override
  String get remoteForgetPhone =>
      'Não poderá comandar o SkyStream aqui até o ligar de novo.';

  @override
  String get remoteForgetDevice =>
      'Este telemóvel não poderá comandar esse dispositivo até os ligar de novo.';

  @override
  String get remoteNotSeen =>
      'Os telemóveis não conseguem encontrar este dispositivo sozinhos. Escreva o endereço dele no telemóvel.';

  @override
  String get remoteNotAllowed =>
      'O SkyStream não tem autorização para procurar dispositivos na sua rede. Autorize-o nas definições deste dispositivo, em Rede local.';

  @override
  String get remoteNotOpened => 'Não foi possível ativar o comando.';

  @override
  String get remoteNoNetwork =>
      'Este dispositivo não está numa rede doméstica.';

  @override
  String get remoteWindows =>
      'Nenhum telemóvel consegue ligar-se? Defina esta rede como privada no Windows. Se não bastar, um administrador tem de autorizar o SkyStream na firewall.';

  @override
  String get remoteYourDevices => 'Os seus dispositivos';

  @override
  String get remoteNearby => 'Nesta rede';

  @override
  String get remoteLooking => 'A procurar TVs e computadores…';

  @override
  String remoteHowTo(String settings, String page) {
    return 'Na TV ou no computador, abra o SkyStream, vá a $settings › $page e ative a opção. Ambos os dispositivos têm de estar na mesma rede Wi-Fi. Não funciona em redes que isolam os dispositivos, como as dos hotéis.';
  }

  @override
  String get remoteTypeAddress => 'Escrever um endereço';

  @override
  String get remoteTypeAddressLine =>
      'Está na TV ou no computador, por baixo do código';

  @override
  String get remoteAddress => 'Endereço';

  @override
  String get remoteAddressWrong =>
      'Esse não é um endereço de uma rede doméstica';

  @override
  String get remoteNobodyThere => 'O SkyStream não responde neste endereço';

  @override
  String remoteCodeHelp(String name) {
    return 'Escreva os seis dígitos que $name mostra.';
  }

  @override
  String get remoteConnect => 'Ligar';

  @override
  String remoteInvite(String name) {
    return 'Ligar este telemóvel a $name?';
  }

  @override
  String get remoteInviteBody => 'Depois, poderá comandar lá o SkyStream.';

  @override
  String remoteInviteKnown(String name) {
    return 'Já existe uma ligação a $name. Volte a ligar só se acabou de ler o código no ecrã desse dispositivo.';
  }

  @override
  String get remoteWrongCode =>
      'O código está errado. Veja o ecrã e escreva-o de novo.';

  @override
  String remoteShowsNone(String name, String settings, String page) {
    return '$name não mostra nenhum código agora. Abra lá $settings › $page.';
  }

  @override
  String remoteBusy(String name) {
    return '$name está a ligar-se a outro telemóvel. Tente novamente daqui a pouco.';
  }

  @override
  String remoteForgotten(String name) {
    return '$name já não reconhece este telemóvel. Ligue-o de novo.';
  }

  @override
  String remoteVersions(String name) {
    return 'Atualize o SkyStream neste telemóvel e em $name.';
  }

  @override
  String remoteConnecting(String name) {
    return 'A ligar a $name…';
  }

  @override
  String remotePlayingOn(String name) {
    return 'A reproduzir em $name';
  }

  @override
  String remoteTitleLooking(String title) {
    return 'A procurar $title…';
  }

  @override
  String remoteTitleMissing(String title) {
    return 'Nenhuma das suas extensões tem $title.';
  }

  @override
  String get remoteButtons => 'Botões';

  @override
  String get remoteKeyboard => 'Teclado';

  @override
  String remoteTypeOn(String name) {
    return 'Escrever em $name';
  }

  @override
  String get remoteTypeHidden =>
      'O que já lá está escrito não é mostrado aqui.';

  @override
  String get remoteUp => 'Para cima';

  @override
  String get remoteDown => 'Para baixo';

  @override
  String get profiles => 'Perfis';

  @override
  String get profilesLine =>
      'Cada pessoa com o seu histórico e os seus favoritos';

  @override
  String get profilesNote =>
      'Cada perfil tem o seu histórico, os seus favoritos e as suas contas de acompanhamento.';

  @override
  String get profilesSwitch =>
      'Para mudar de perfil, prima a imagem no topo do Início.';

  @override
  String get profileSwitch => 'Mudar de perfil';

  @override
  String get profileWho => 'Quem está a ver?';

  @override
  String get profileAdd => 'Adicionar perfil';

  @override
  String get profilesEdit => 'Editar perfis';

  @override
  String get profileEdit => 'Editar perfil';

  @override
  String get profileFirst => 'Perfil 1';

  @override
  String profileLocked(String name) {
    return '$name, com PIN';
  }

  @override
  String get profileName => 'Nome';

  @override
  String get profileNameNeeded => 'Escreva um nome';

  @override
  String profileNameLong(int count) {
    return 'Máximo de $count caracteres';
  }

  @override
  String profilesFull(int count) {
    return 'Neste dispositivo cabem $count perfis';
  }

  @override
  String get profilePin => 'PIN';

  @override
  String get profilePinAsked => 'Pedido ao abrir este perfil';

  @override
  String get profilePinChange => 'Alterar PIN';

  @override
  String profilePinOf(String name) {
    return 'PIN de $name';
  }

  @override
  String get profilePinChoose => 'Escolha um PIN';

  @override
  String get profilePinAgain => 'Escreva-o mais uma vez';

  @override
  String get profilePinDiffers => 'Os dois PIN não coincidem. Escolha de novo.';

  @override
  String get profilePinNote => 'Quatro dígitos';

  @override
  String profilePinWrong(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'PIN errado. Restam $count tentativas',
      one: 'PIN errado. Resta $count tentativa',
    );
    return '$_temp0';
  }

  @override
  String profilePinWait(String time) {
    return 'Demasiados PIN errados. Tente novamente daqui a $time';
  }

  @override
  String profilePinDigits(int count, int all) {
    return '$count de $all dígitos';
  }

  @override
  String get profilePinDelete => 'Apagar o último dígito';

  @override
  String get profilePinForgot => 'Esqueceu-se do PIN?';

  @override
  String profileForgetTitle(String name) {
    return 'Remover o perfil $name deste dispositivo?';
  }

  @override
  String profileEmptyTitle(String name) {
    return 'Esvaziar o perfil $name neste dispositivo?';
  }

  @override
  String get profileForgetBody =>
      'Um PIN esquecido não pode ser mostrado nem ignorado. O histórico, os favoritos e as marcas de visto do perfil, e as credenciais dele para os serviços de acompanhamento, serão apagados deste dispositivo.';

  @override
  String get profileForget => 'Remover';

  @override
  String get profileEmpty => 'Esvaziar';

  @override
  String get profileDelete => 'Apagar perfil';

  @override
  String profileDeleteTitle(String name) {
    return 'Apagar o perfil $name?';
  }

  @override
  String get profilesResetOthers =>
      'Os outros perfis deste dispositivo serão apagados, com tudo o que contêm.';

  @override
  String get profileDeleteBody =>
      'O histórico, os favoritos e as marcas de visto do perfil, e as credenciais dele para os serviços de acompanhamento, serão apagados, também nos seus outros dispositivos se estiverem sincronizados.';

  @override
  String get profileKeptApart => 'Próprio de cada perfil';

  @override
  String get profileOwnHistory => 'Histórico, favoritos e marcas de visto';

  @override
  String get profileOwnHistoryNote => 'Cada perfil tem os seus';

  @override
  String get profileOwnTrackers => 'Contas de acompanhamento';

  @override
  String get profileShared =>
      'As extensões, as transferências e as definições da aplicação são comuns a todos neste dispositivo.';

  @override
  String get profilePinIsALock =>
      'Um PIN impede que outras pessoas abram um perfil. Não encripta nada.';

  @override
  String get profileFaceSmile => 'A sorrir';

  @override
  String get profileFaceLaugh => 'A rir';

  @override
  String get profileFaceShades => 'Com óculos de sol';

  @override
  String get profileFaceSurprise => 'Com cara de surpresa';

  @override
  String get profileFaceSquint => 'De olhos bem fechados';

  @override
  String get profileFaceWink => 'A piscar o olho';

  @override
  String get profileFaceSleep => 'A dormir';

  @override
  String get profileFaceTongue => 'Com a língua de fora';

  @override
  String get backupAndSync => 'Cópia de segurança e sincronização';

  @override
  String get backupAndSyncLine =>
      'Guarde os seus dados num ficheiro ou recupere-os';

  @override
  String get backupAndSyncLineBoth =>
      'Os seus dados em todos os dispositivos ou num ficheiro';

  @override
  String get backup => 'Cópia de segurança';

  @override
  String get backupSave => 'Guardar uma cópia';

  @override
  String get backupSaveLine =>
      'Histórico, favoritos, extensões e definições num só ficheiro';

  @override
  String get backupRestoreFrom => 'Restaurar a partir de um ficheiro';

  @override
  String get backupRestoreFromLine => 'Primeiro vê o que ele contém';

  @override
  String get backupUndo => 'Anular o último restauro';

  @override
  String get backupUndoLine => 'Possível até o SkyStream ser fechado';

  @override
  String get backupProtect => 'Proteger com palavra-passe';

  @override
  String get backupOpenNote =>
      'Quem tiver o ficheiro pode lê-lo. Por isso, as suas credenciais, as chaves API, os endereços dos complementos e o que as extensões guardaram não são incluídos.';

  @override
  String get backupSealedNote =>
      'Vai tudo para o ficheiro, incluindo as suas credenciais. Sem a palavra-passe, ninguém o pode abrir. Não há forma de a repor.';

  @override
  String get backupPasswordAgain => 'Palavra-passe, mais uma vez';

  @override
  String backupPasswordShort(int count) {
    return 'Mínimo de $count caracteres';
  }

  @override
  String get backupPasswordDiffers => 'As duas palavras-passe não coincidem';

  @override
  String get backupNobody => 'Selecione um perfil';

  @override
  String get backupSaveShort =>
      'Uma credencial ou uma chave não pôde ser lida e falta no ficheiro.';

  @override
  String get backupSaved => 'Cópia de segurança guardada';

  @override
  String get backupSaveFailed =>
      'Não foi possível guardar a cópia de segurança';

  @override
  String backupNoneFound(String folder) {
    return 'O SkyStream não vê nenhuma cópia de segurança em $folder';
  }

  @override
  String get backupOtherFile => 'Escolher outro ficheiro';

  @override
  String get backupNoWindow =>
      'Este dispositivo não tem uma janela para escolher ficheiros.';

  @override
  String get backupNotOne =>
      'Este ficheiro não é uma cópia de segurança do SkyStream.';

  @override
  String get backupNewer =>
      'Esta cópia de segurança é de uma versão mais recente do SkyStream. Atualize primeiro a aplicação.';

  @override
  String get backupDamaged =>
      'Esta cópia de segurança está danificada ou incompleta.';

  @override
  String get backupTooLarge =>
      'É demasiado grande para uma cópia de segurança.';

  @override
  String get backupOpenHelp =>
      'Esta cópia de segurança está protegida. Escreva a palavra-passe com que foi guardada.';

  @override
  String get backupOpen => 'Abrir cópia de segurança';

  @override
  String get backupWrongPassword => 'Essa não é a palavra-passe desta cópia';

  @override
  String get backupRestore => 'Restaurar';

  @override
  String backupFrom(String system, String date) {
    return 'Cópia de segurança do SkyStream ($system), $date';
  }

  @override
  String backupFromDate(String date) {
    return 'Cópia de segurança do SkyStream, $date';
  }

  @override
  String get backupTrust =>
      'Restaure apenas uma cópia de segurança feita por si ou em que confie.';

  @override
  String get backupHistory => 'Histórico e marcas de visto';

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
      other: '$count episódios',
      one: '$count episódio',
    );
    return '$_temp0';
  }

  @override
  String backupRepositories(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count repositórios',
      one: '$count repositório',
    );
    return '$_temp0';
  }

  @override
  String get backupSettingsHold => 'Reprodutor, legendas, rede e mais';

  @override
  String get backupAccountsHold => 'Credenciais, palavras-passe e chaves API';

  @override
  String get backupAccountsNone =>
      'Só numa cópia de segurança com palavra-passe';

  @override
  String get backupNone => 'Nada nesta cópia de segurança';

  @override
  String get backupHere => 'O que está agora neste dispositivo';

  @override
  String get backupKeep => 'Manter e adicionar';

  @override
  String get backupKeepNote =>
      'Tudo o que está aqui fica. Se algo estiver nos dois lados, conta o mais recente.';

  @override
  String get backupReplace => 'Substituir';

  @override
  String get backupNotWhole =>
      'Uma parte deste ficheiro falta ou não pode ser lida. Por isso, só é possível adicioná-lo ao que está aqui, e nada é substituído.';

  @override
  String get backupReplaceNote =>
      'O que selecionar fica igual ao que está na cópia de segurança. O que a cópia de segurança não tiver será apagado deste dispositivo.';

  @override
  String get backupReplaceTitle => 'Substituir o que está aqui?';

  @override
  String get backupCanUndo => 'Pode anular isto até o SkyStream ser fechado.';

  @override
  String get backupRestored => 'Cópia de segurança restaurada';

  @override
  String backupAdded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count entradas adicionadas',
      one: '$count entrada adicionada',
    );
    return '$_temp0';
  }

  @override
  String backupChanged(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count alteradas',
      one: '$count alterada',
    );
    return '$_temp0';
  }

  @override
  String backupRemoved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count apagadas',
      one: '$count apagada',
    );
    return '$_temp0';
  }

  @override
  String get backupNothingNew => 'Já estava tudo aqui.';

  @override
  String backupUnread(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Não foi possível ler $count entradas.',
      one: 'Não foi possível ler $count entrada.',
    );
    return '$_temp0';
  }

  @override
  String backupAddonsByHand(String names) {
    return 'Volte a adicionar por si estes repositórios e complementos, os endereços deles não estão no ficheiro: $names';
  }

  @override
  String get backupStartsAnew =>
      'O SkyStream vai agora reiniciar para que as credenciais fiquem ativas.';

  @override
  String get backupRestoreFailed =>
      'Nem tudo foi restaurado. Tente novamente ou anule o restauro em Cópia de segurança e sincronização.';

  @override
  String get backupUndoTitle => 'Anular o último restauro?';

  @override
  String get backupUndoBody =>
      'O que a cópia de segurança trouxe ou alterou volta a ficar como estava antes. O que tiver alterado desde então mantém-se. As extensões que foram instaladas também se mantêm.';

  @override
  String get backupUndoKeepsAccounts =>
      'As suas credenciais ficam como estão agora, porque não foi possível ler todas antes do restauro.';

  @override
  String get backupUndone => 'Restauro anulado';

  @override
  String get collections => 'Coleções';

  @override
  String get collectionsAllBookmarks => 'Todos os favoritos';

  @override
  String get collectionNew => 'Nova coleção';

  @override
  String get collectionAdd => 'Adicionar a uma coleção';

  @override
  String collectionTitles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count títulos',
      one: '$count título',
      zero: 'Ainda sem títulos',
    );
    return '$_temp0';
  }

  @override
  String get collectionName => 'Nome';

  @override
  String collectionNameFault(int count) {
    return 'Dê-lhe um nome com $count caracteres, no máximo.';
  }

  @override
  String get collectionRename => 'Mudar o nome';

  @override
  String get collectionChangeOrder => 'Alterar a ordem';

  @override
  String get collectionOrderByRemote =>
      'Prima OK para pegar num título, mova-o com as setas e prima OK de novo.';

  @override
  String get fieldPressOk => 'Prima OK para escrever';

  @override
  String get collectionOrderByHand =>
      'Arraste os títulos para a ordem que quiser.';

  @override
  String collectionPlace(int number, int count) {
    return '$number de $count';
  }

  @override
  String collectionDeleteAsk(String name) {
    return 'Apagar “$name”?';
  }

  @override
  String get collectionDeleteKeeps =>
      'Os títulos continuam nos seus favoritos.';

  @override
  String get collectionTakeOut => 'Remover desta coleção';

  @override
  String collectionAdded(String name) {
    return 'Adicionado a “$name”';
  }

  @override
  String collectionTakenOut(String name) {
    return 'Removido de “$name”';
  }

  @override
  String get collectionEmpty =>
      'Para adicionar um título, escolha “Adicionar a uma coleção” no menu dele.';

  @override
  String get sync => 'Sincronização';

  @override
  String get syncLine =>
      'Histórico, favoritos, marcas de visto, extensões e definições. Tudo é encriptado antes de sair deste dispositivo.';

  @override
  String get syncLater =>
      'De momento, não é possível contactar o servidor. A aplicação volta a tentar sozinha.';

  @override
  String get syncWaiting =>
      'Ligado. Abra o SkyStream também no seu outro dispositivo, para que os dados dele possam chegar aqui.';

  @override
  String get syncGone =>
      'A sincronização terminou: foi terminada noutro dispositivo, ou este não foi usado durante muito tempo. O que está aqui fica. Para continuar, volte a ativá-la ou introduza um código.';

  @override
  String get syncTooOld =>
      'Outro dispositivo tem uma versão mais recente do SkyStream. Atualize a aplicação neste para continuar a sincronizar.';

  @override
  String get syncStuck =>
      'A sincronização não pode continuar: o cofre de palavras-passe deste dispositivo está bloqueado ou já não há espaço. A aplicação volta a tentar sozinha.';

  @override
  String get syncHeld =>
      'A sincronização está em pausa, porque o SkyStream não arrancou bem da última vez. Feche a aplicação, abra-a de novo e tente outra vez.';

  @override
  String get syncNotKept =>
      'Este dispositivo não conseguiu guardar a chave da sincronização. O cofre de palavras-passe pode estar bloqueado: desbloqueie-o ou reinicie o dispositivo e tente novamente.';

  @override
  String get syncKeyUnprotected =>
      'O armazenamento protegido deste dispositivo não aceita a chave da sincronização do SkyStream, por isso ela fica no ficheiro de definições da aplicação. Quem ler esse ficheiro, como outros programas podem fazer num Mac, pode ver e alterar o que os seus dispositivos partilham.';

  @override
  String get syncYourDevices => 'Os seus dispositivos';

  @override
  String syncSynced(String when) {
    return 'Sincronizado $when';
  }

  @override
  String get syncThisDevice => 'Este dispositivo';

  @override
  String get syncPhone => 'Telemóvel';

  @override
  String get syncTablet => 'Tablet';

  @override
  String get syncTv => 'TV';

  @override
  String get syncComputer => 'Computador';

  @override
  String get syncAdd => 'Adicionar dispositivo';

  @override
  String get syncAddLine =>
      'Mostra um código para ler com a câmara ou escrever';

  @override
  String get syncPicture => 'Código QR com o código escrito ao lado';

  @override
  String get syncScan => 'Leia este código QR com o outro dispositivo';

  @override
  String syncOrType(String settings, String page, String enter) {
    return 'Ou, nesse dispositivo, vá a $settings › $page › $enter e escreva este código:';
  }

  @override
  String get syncOnce =>
      'Funciona uma única vez, durante os próximos 10 minutos';

  @override
  String get syncRanOut => 'Este código expirou.';

  @override
  String syncCame(String name) {
    return 'Ligação estabelecida com $name';
  }

  @override
  String get syncEnter => 'Introduzir código';

  @override
  String get syncEnterLine => 'De um dispositivo que tem os seus dados';

  @override
  String syncEnterHelp(String settings, String page, String add) {
    return 'No dispositivo que tem os seus dados, vá a $settings › $page › $add. Depois, escreva aqui o código que ele mostra.';
  }

  @override
  String get syncConnecting => 'A ligar… Pode demorar alguns segundos.';

  @override
  String get syncCodeShort =>
      'Um código tem 12 caracteres, entre letras e números';

  @override
  String get syncCodeWrong =>
      'Este código não funciona, ou já não funciona. Cada código serve uma única vez, durante 10 minutos: mostre um novo no outro dispositivo.';

  @override
  String get syncTooMany =>
      'Demasiadas tentativas a partir da sua rede. Espere uma hora e tente novamente.';

  @override
  String get syncTooManyToday =>
      'Demasiadas tentativas a partir da sua rede por hoje. Tente novamente amanhã.';

  @override
  String get syncFull =>
      'De momento, o servidor não tem lugar para novos dispositivos. Tente novamente noutro dia.';

  @override
  String get syncUnreachable =>
      'Não foi possível contactar o servidor. Verifique a ligação ou tente novamente mais tarde. Nada foi alterado.';

  @override
  String get syncAskTitle =>
      'Partilhar os seus dados com os dispositivos associados a este código?';

  @override
  String get syncAskShared =>
      'A partir de agora, este dispositivo e os associados ao código partilham entre si o histórico, os favoritos, as marcas de visto, os perfis, as extensões e as definições.';

  @override
  String get syncAskHistories =>
      'O histórico deste dispositivo e o dos outros serão unidos e não poderão voltar a ser separados.';

  @override
  String syncAskProfile(String name) {
    return 'O perfil $name e o primeiro perfil dos outros dispositivos passam a ser um só. Os históricos de ambos serão unidos e não poderão voltar a ser separados.';
  }

  @override
  String get syncAskStays =>
      'As credenciais, as chaves, as palavras-passe e as transferências ficam neste dispositivo.';

  @override
  String get syncAskOwn =>
      'Continue apenas se este código estiver num dispositivo seu, que tem à sua frente. Se alguém lho enviou, essa pessoa veria o seu histórico de visualizações e poderia alterá-lo, e as extensões dela viriam para este dispositivo.';

  @override
  String get syncConnect => 'Ligar';

  @override
  String get syncJoined =>
      'Ligado. O que está nos seus outros dispositivos vai chegando em segundo plano.';

  @override
  String get syncAlready => 'Este dispositivo já se sincroniza com outros';

  @override
  String syncAlreadyLine(String sync) {
    return 'Para o ligar a outros dispositivos, desative primeiro “$sync” aqui.';
  }

  @override
  String get syncOffTitle => 'Desativar a sincronização?';

  @override
  String get syncOffLine =>
      'O que está neste dispositivo fica aqui, e os outros continuam sem ele. Também pode terminar a sincronização em todos os dispositivos: nesse caso, é apagado o que o servidor guarda.';

  @override
  String get syncOffHere => 'Só aqui';

  @override
  String get syncOffAll => 'Em todos os dispositivos';

  @override
  String get syncAddons => 'A adicionar por si';

  @override
  String syncAddonsBody(String page, String names) {
    return 'Os endereços deles podem conter uma chave pessoal, por isso não são sincronizados. Adicione-os em $page: $names';
  }

  @override
  String get backupOthersToo =>
      'Os seus outros dispositivos que se sincronizam com este também mudam.';

  @override
  String backupSyncIsEasier(String sync) {
    return 'Para levar os seus dados para outro dispositivo, é mais fácil usar “$sync”: não precisa de nenhum ficheiro.';
  }

  @override
  String get settingsResetEndsSync =>
      'A sincronização termina neste dispositivo. Os seus outros dispositivos mantêm o que têm.';

  @override
  String get backupUndoConfirm => 'Anular o restauro';

  @override
  String get discordStatus => 'Estado do Discord';

  @override
  String get discordStatusLine =>
      'Mostra aos amigos no Discord o que está a ver';

  @override
  String get forYou => 'Para si';

  @override
  String get forYouLine =>
      'Uma lista no Início, escolhida a partir do que vê e dos seus favoritos';

  @override
  String get notInterested => 'Não me interessa';

  @override
  String accountPageHelpOpen(String service) {
    return 'Abra a página do $service e autorize lá o SkyStream.';
  }

  @override
  String get accountPageHelpTv =>
      'Leia o código QR com o telemóvel, ou vá ao endereço em qualquer dispositivo. Depois, autorize lá o SkyStream.';

  @override
  String accountPageNoBrowser(String address) {
    return 'Nenhum navegador abriu. Vá a $address em qualquer dispositivo.';
  }

  @override
  String get accountTmdbKeeps =>
      'A sua lista para ver e as suas avaliações ficam no TMDB.';

  @override
  String get tmdbWatchlist => 'Lista para ver do TMDB';

  @override
  String get tmdbWatchlistAdd => 'Adicionar à lista para ver do TMDB';

  @override
  String get tmdbWatchlistRemove => 'Remover da lista para ver do TMDB';

  @override
  String get tmdbWatchlistEmpty =>
      'Para adicionar um título, escolha “Adicionar à lista para ver do TMDB” no menu dele.';

  @override
  String get tmdbRate => 'Avaliar no TMDB';

  @override
  String get tmdbRatingRemove => 'Remover avaliação';

  @override
  String get tmdbRatingRemoved => 'Avaliação removida';

  @override
  String tmdbStars(int count) {
    return '$count de 10 estrelas';
  }

  @override
  String get debridServiceNames => 'Real-Debrid, AllDebrid, TorBox';

  @override
  String get importNewsDone => 'Agora está tudo aqui';

  @override
  String get importNewsNotThisTime => 'Também não resultou desta vez';

  @override
  String get importNewsStartsAnew =>
      'O SkyStream vai agora reiniciar para mostrar o que foi transferido.';

  @override
  String get titleOfflineSaved => 'Sem ligação · as suas transferências';

  @override
  String get server => 'Servidor';

  @override
  String get serverLineOurs =>
      'A sincronização e “Ver em grupo” usam o servidor do SkyStream';

  @override
  String serverLineOwn(String server) {
    return 'A sincronização e “Ver em grupo” usam $server';
  }

  @override
  String get serverLineNone =>
      'Para a sincronização e “Ver em grupo”: um servidor próprio';

  @override
  String get serverHelp =>
      'O SkyStream encripta tudo antes que saia deste dispositivo. Se não quiser usar o servidor do SkyStream, pode pôr um seu online gratuitamente.';

  @override
  String get serverGuide => 'Como criar um';

  @override
  String get serverUse => 'Usar este servidor';

  @override
  String get serverUseOurs => 'Usar o servidor do SkyStream';

  @override
  String get serverWantsHttps =>
      'Fora da sua rede doméstica, o endereço tem de começar por https://.';

  @override
  String get serverNotReached =>
      'O servidor não responde. Verifique o endereço e a ligação.';

  @override
  String get serverOther =>
      'Existe algo neste endereço, mas não é um servidor para o SkyStream.';

  @override
  String get serverUnready =>
      'Este servidor não está totalmente configurado ou é demasiado antigo. Volte a executar a instalação no seu computador.';

  @override
  String get serverMoveTitle =>
      'Sair da sincronização atual deste dispositivo?';

  @override
  String get serverMoveBody =>
      'Este dispositivo começa uma nova sincronização no outro servidor. O que está neste dispositivo fica. Os seus outros dispositivos continuam juntos sem ele. Adicione-os depois à nova sincronização.';

  @override
  String syncAskServer(String server) {
    return 'A sincronização dos outros dispositivos usa o servidor $server, e não o do SkyStream. Este dispositivo passa então a usar também esse servidor, incluindo para ver em grupo.';
  }

  @override
  String get syncAskServerOurs =>
      'A sincronização dos outros dispositivos usa o servidor do SkyStream. Este dispositivo volta então a usá-lo, incluindo para ver em grupo.';

  @override
  String syncOtherServer(String server) {
    return 'Se o seu outro dispositivo usar outro servidor, escolha primeiro o mesmo aqui, em “$server”.';
  }

  @override
  String syncAddServer(String row, String server) {
    return 'Se escrever o código, introduza primeiro lá, em “$row”, este servidor: $server';
  }

  @override
  String partyAskTitle(String server) {
    return 'Ligar a $server?';
  }

  @override
  String get partyAskBody =>
      'Este grupo não está no servidor do SkyStream, mas num que alguém gere por conta própria. Quem o gere vê o seu endereço de Internet e quando está presente, mas não os títulos, os nomes nem as mensagens. Continue apenas se souber quem o convidou.';

  @override
  String partyOn(String server) {
    return 'Este grupo está no servidor $server.';
  }

  @override
  String get partyInviteLine =>
      'Envie o convite aos outros ou deixe-os ler a imagem. O código sozinho não chega.';

  @override
  String get partyInviteCopy => 'Copiar convite';

  @override
  String partyInvitationLink(String title, String link) {
    return 'Vê $title comigo no SkyStream. Abre este link, ou abre as Definições no SkyStream, escolhe “Juntar-se com um código” e cola-o aí: $link';
  }

  @override
  String get partyPasteInvitation =>
      'Se o grupo estiver num servidor próprio, cole aqui o convite completo.';

  @override
  String get partyTryOurs => 'Procurar no servidor do SkyStream';

  @override
  String get titleDownloadOnMobileData => 'Está a usar dados móveis.';
}

/// The translations for Portuguese, as used in Brazil (`pt_BR`).
class AppLocalizationsPtBr extends AppLocalizationsPt {
  AppLocalizationsPtBr() : super('pt_BR');

  @override
  String get appTitle => 'SkyStream';

  @override
  String get languageName => 'Português (Brasil)';

  @override
  String get home => 'Início';

  @override
  String get search => 'Pesquisar';

  @override
  String get explore => 'Explorar';

  @override
  String get exploreAnime => 'Explorar animes';

  @override
  String get library => 'Biblioteca';

  @override
  String get settings => 'Configurações';

  @override
  String get extensions => 'Extensões';

  @override
  String get retry => 'Tentar Novamente';

  @override
  String get factoryReset => 'Redefinir Tudo';

  @override
  String get startupError => 'Erro de Inicialização';

  @override
  String get general => 'Geral';

  @override
  String get recordWatchHistory => 'Gravar Histórico';

  @override
  String get fullScreenMode => 'Tela Cheia';

  @override
  String get defaultHomeScreen => 'Tela Inicial Padrão';

  @override
  String get player => 'Player';

  @override
  String get defaultPlayer => 'Player Padrão';

  @override
  String get leftGesture => 'Gesto Esquerdo';

  @override
  String get rightGesture => 'Gesto Direito';

  @override
  String get doubleTapToSeek => 'Toque Duplo para Avançar/Voltar';

  @override
  String get swipeToSeek => 'Deslizar para Avançar/Voltar';

  @override
  String get seekDuration => 'Duração do Salto';

  @override
  String get defaultResizeMode => 'Modo de Redimensionamento';

  @override
  String get hardwareDecoding => 'Decodificação de Hardware';

  @override
  String get network => 'Rede';

  @override
  String get dnsOverHttps => 'DNS sobre HTTPS';

  @override
  String get dohProvider => 'Provedor DoH';

  @override
  String get githubProxy => 'Proxy do GitHub';

  @override
  String get githubProxySubtitle =>
      'Roteia os downloads de extensões pelo jsDelivr para contornar bloqueios do provedor.';

  @override
  String get manageExtensions => 'Gerenciar Extensões';

  @override
  String get resetDataKeepExtensions => 'Limpar Dados (Manter Extensões)';

  @override
  String get developer => 'Desenvolvedor';

  @override
  String get developerOptions => 'Opções do Desenvolvedor';

  @override
  String get about => 'Sobre';

  @override
  String get version => 'Versão';

  @override
  String get openSourceLicences => 'Licenças de código aberto';

  @override
  String get openSourceLicencesSubtitle =>
      'O SkyStream é software livre sob a GNU GPL v3';

  @override
  String get appLegalese =>
      'Copyright © 2025–2026 Colaboradores do SkyStream.\nO SkyStream é software livre: você pode redistribuí-lo e modificá-lo nos termos da Licença Pública Geral GNU, versão 3. Ele é oferecido SEM NENHUMA GARANTIA. O código-fonte está em github.com/akashdh11/skystream.';

  @override
  String get enabled => 'Ativado';

  @override
  String get disabled => 'Desativado';

  @override
  String get discord => 'Discord';

  @override
  String get discordSubtitle => 'Junte-se ao nosso servidor';

  @override
  String get telegram => 'Telegram';

  @override
  String get telegramSubtitle => 'Junte-se ao nosso canal';

  @override
  String developedBy(String name) {
    return 'Desenvolvido por $name';
  }

  @override
  String get system => 'Sistema';

  @override
  String get dark => 'Escuro';

  @override
  String get light => 'Claro';

  @override
  String get later => 'Mais Tarde';

  @override
  String get updateNow => 'Atualizar Agora';

  @override
  String get save => 'Salvar';

  @override
  String get cancel => 'Cancelar';

  @override
  String get close => 'Fechar';

  @override
  String get delete => 'Excluir';

  @override
  String get viewDetails => 'Ver Detalhes';

  @override
  String get clearAll => 'Limpar Tudo';

  @override
  String get all => 'Tudo';

  @override
  String get none => 'Nenhum';

  @override
  String get confirmDownload => 'Confirmar Download';

  @override
  String get downloadNow => 'Baixar Agora';

  @override
  String get downloadUnavailable => 'Indisponível';

  @override
  String get selectAnotherSource => 'Selecionar Outro';

  @override
  String get watchHistoryCleared => 'Histórico de visualização limpo';

  @override
  String get downloadingUpdate => 'Baixando atualização…';

  @override
  String updateAvailableTag(String tag) {
    return 'Atualização Disponível: $tag';
  }

  @override
  String get selectProviderToStart => 'Selecione um provedor para começar';

  @override
  String get continueWatching => 'Continuar Assistindo';

  @override
  String get noInternetConnection => 'Sem Conexão com a Internet';

  @override
  String get goToDownloads => 'Ir para Downloads';

  @override
  String get selectProvider => 'Selecionar Provedor';

  @override
  String get searchHint => 'Pesquisar filmes, séries…';

  @override
  String get recentSearches => 'Pesquisas recentes';

  @override
  String removeFromSearchHistory(String query) {
    return 'Remover $query do histórico de pesquisa';
  }

  @override
  String get noResultsFound => 'Nenhum resultado encontrado.';

  @override
  String get popularMovies => 'Filmes Populares';

  @override
  String get popularTVShows => 'Séries Populares';

  @override
  String get newMovies => 'Novos Filmes';

  @override
  String get newTVShows => 'Novas Séries';

  @override
  String get featuredMovies => 'Filmes em Destaque';

  @override
  String get featuredTVShows => 'Séries em Destaque';

  @override
  String get downloads => 'Downloads';

  @override
  String get bookmarks => 'Favoritos';

  @override
  String get noDownloadsYet => 'Nenhum download ainda';

  @override
  String get deleteAll => 'Excluir Tudo';

  @override
  String get completed => 'Concluído';

  @override
  String get statusFinished => 'Concluído';

  @override
  String get statusFailed => 'Falhou';

  @override
  String get statusCanceled => 'Cancelado';

  @override
  String get statusPaused => 'Pausado';

  @override
  String get language => 'Idioma';

  @override
  String get english => 'Inglês';

  @override
  String get hindi => 'Hindi';

  @override
  String get kannada => 'Canarês';

  @override
  String get unknown => 'Desconhecido';

  @override
  String get on => 'Ligado';

  @override
  String get off => 'Desligado';

  @override
  String get resetDataSubtitle =>
      'Limpar configurações, favoritos e histórico, manter extensões';

  @override
  String get factoryResetSubtitle =>
      'Excluir todos os dados, configurações e extensões';

  @override
  String get developerOptionsSubtitle =>
      'Ferramentas de depuração e reprodução local';

  @override
  String get loading => 'Carregando…';

  @override
  String get sec => 'seg';

  @override
  String get min => 'min';

  @override
  String playerRewindSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Voltar $count segundos',
      one: 'Voltar $count segundo',
    );
    return '$_temp0';
  }

  @override
  String playerForwardSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Avançar $count segundos',
      one: 'Avançar $count segundo',
    );
    return '$_temp0';
  }

  @override
  String get builtInPlayer => 'Player integrado';

  @override
  String get customNotSet => 'Personalizado (não definido)';

  @override
  String get left => 'Esquerdo';

  @override
  String get right => 'Direito';

  @override
  String size(int size) {
    return 'Tamanho: $size';
  }

  @override
  String get background => 'Fundo';

  @override
  String get customDohUrlLabel => 'URL DoH Personalizado';

  @override
  String get enterCustomDohUrl => 'Insira sua própria URL DoH';

  @override
  String get resetDataDialogTitle => 'Redefinir Dados?';

  @override
  String get resetDataDialogContent =>
      'As configurações, os favoritos e o histórico serão limpos. As extensões instaladas NÃO serão excluídas.';

  @override
  String get factoryResetDialogTitle => 'Redefinir Tudo?';

  @override
  String get factoryResetDialogContent =>
      'Isso excluirá TUDO: favoritos, histórico, configurações e TODAS as extensões. Não é possível desfazer.';

  @override
  String get synopsis => 'Sinopse';

  @override
  String get noDescription => 'Nenhuma descrição disponível.';

  @override
  String get videoAlreadyDownloadedPrompt =>
      'Este vídeo já foi baixado. O que deseja fazer?';

  @override
  String get playNow => 'Reproduzir Agora';

  @override
  String get upNext => 'A seguir';

  @override
  String get no => 'Não';

  @override
  String get downloadPaused => 'Download Pausado';

  @override
  String get downloading => 'Baixando';

  @override
  String get speed => 'Velocidade';

  @override
  String get remaining => 'Restante';

  @override
  String get resume => 'Retomar';

  @override
  String get pause => 'Pausar';

  @override
  String get subtitles => 'Legendas';

  @override
  String get options => 'Opções';

  @override
  String get noSubtitlesFound => 'Nenhuma legenda encontrada';

  @override
  String get playbackSpeed => 'Velocidade de Reprodução';

  @override
  String get resetDelay => 'Redefinir Atraso';

  @override
  String get resetToDefault => 'Redefinir Padrão';

  @override
  String get fontSize => 'Tamanho da Fonte';

  @override
  String get textColor => 'Cor do Texto';

  @override
  String get backgroundColor => 'Cor de Fundo';

  @override
  String get searchSubtitleNameHint => 'Nome da legenda…';

  @override
  String removeRepoConfirm(String repoName) {
    return 'Remover $repoName?';
  }

  @override
  String get addRepository => 'Adicionar Repositório';

  @override
  String get installed => 'Instalado';

  @override
  String get repositories => 'Repositórios';

  @override
  String get install => 'Instalar';

  @override
  String installFromThisRepositoryTitle(String pluginName) {
    return 'Instalar $pluginName deste repositório?';
  }

  @override
  String installFromThisRepositoryMessage(
    String source,
    String version,
    String repoName,
  ) {
    return 'A cópia que você tem veio de $source. A versão $version de $repoName ficará no lugar dela e, a partir daí, as atualizações virão só de $repoName.';
  }

  @override
  String get error => 'Erro';

  @override
  String get ok => 'OK';

  @override
  String get movies => 'Filmes';

  @override
  String get series => 'Séries';

  @override
  String get anime => 'Anime';

  @override
  String get liveStreams => 'TV ao vivo';

  @override
  String get debug => 'DEPURAÇÃO';

  @override
  String get startOver => 'Recomeçar';

  @override
  String get goBack => 'Voltar';

  @override
  String get restartApp => 'Reiniciar o app';

  @override
  String get resolving => 'Resolvendo…';

  @override
  String get downloaded => 'Baixado';

  @override
  String get download => 'Download';

  @override
  String get streamUrl => 'URL de Stream';

  @override
  String get play => 'Reproduzir';

  @override
  String pausedAt(String time) {
    return 'Pausado em $time';
  }

  @override
  String get confirmClearHistory => 'Limpar todo o histórico?';

  @override
  String seasonWithNumber(Object number) {
    return 'Temporada $number';
  }

  @override
  String get starting => 'Iniciando…';

  @override
  String percentWatched(int percent) {
    return '$percent% assistido';
  }

  @override
  String get sub => 'Leg';

  @override
  String get dub => 'Dub';

  @override
  String playEpisode(String label, Object season, Object episode) {
    return '$label T$season E$episode';
  }

  @override
  String playEpisodeOnly(String label, int episode) {
    return '$label E$episode';
  }

  @override
  String get debugTools => 'Ferramentas de Depuração';

  @override
  String get playLocalVideo => 'Vídeo Local';

  @override
  String get playLocalVideoSubtitle => 'Reproduzir do dispositivo';

  @override
  String get streamUrlSubtitle => 'Reproduzir via URL';

  @override
  String get streamTorrent => 'Stream Torrent';

  @override
  String get streamTorrentSubtitle => 'Selecionar arquivo torrent';

  @override
  String get enterVideoUrlHint => 'URL do Vídeo';

  @override
  String get networkStream => 'Stream de Rede';

  @override
  String removedFromHistory(String title) {
    return 'Removido: $title';
  }

  @override
  String get custom => 'Personalizado';

  @override
  String get removeFromHistory => 'Remover do Histórico';

  @override
  String get live => 'AO VIVO';

  @override
  String get volume => 'Volume';

  @override
  String get decrease => 'Diminuir';

  @override
  String get increase => 'Aumentar';

  @override
  String get brightness => 'Brilho';

  @override
  String get fit => 'Ajustar';

  @override
  String get zoom => 'Zoom';

  @override
  String get stretch => 'Esticar';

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
    return 'Fonte para $playerName';
  }

  @override
  String get goToExtensions => 'Ir para extensões';

  @override
  String get availableSources => 'Fontes Disponíveis';

  @override
  String get seasons => 'Temporadas';

  @override
  String get episodes => 'Episódios';

  @override
  String get selectSourceToPlay =>
      'Escolha uma fonte em “Fontes Disponíveis” para reproduzir.';

  @override
  String episodeCountOnly(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString Episódios',
      one: '$countString Episódio',
    );
    return '$_temp0';
  }

  @override
  String get noEpisodesFound => 'Nenhum episódio encontrado';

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
  String get sources => 'Fontes';

  @override
  String get tracks => 'Faixas';

  @override
  String get content => 'Conteúdo';

  @override
  String get stats => 'Estatísticas';

  @override
  String get resize => 'Tamanho';

  @override
  String get next => 'Próximo';

  @override
  String get previous => 'Anterior';

  @override
  String get pip => 'PiP';

  @override
  String get rotate => 'Girar';

  @override
  String get windowed => 'Janela';

  @override
  String get fullscreen => 'Tela Cheia';

  @override
  String get movieDetails => 'Detalhes';

  @override
  String get showDetails => 'Detalhes da série';

  @override
  String get tagline => 'Slogan';

  @override
  String get status => 'Status';

  @override
  String get releaseDate => 'Data de Lançamento';

  @override
  String get firstAirDate => 'Primeira Transmissão';

  @override
  String get originalLanguage => 'Idioma Original';

  @override
  String get originCountry => 'País de Origem';

  @override
  String get budgetLabel => 'Orçamento';

  @override
  String get revenueLabel => 'Receita';

  @override
  String get paused => 'Pausado';

  @override
  String get watched => 'Assistido';

  @override
  String get watching => 'Assistindo';

  @override
  String get lastWatched => 'Visto por último';

  @override
  String get movie => 'Filme';

  @override
  String get director => 'Diretor';

  @override
  String get creator => 'Criador';

  @override
  String get showMore => 'Ler mais';

  @override
  String get showLess => 'Menos';

  @override
  String get viewAll => 'Ver Tudo';

  @override
  String get serverError => 'Erro de servidor.';

  @override
  String get generalError => 'Ocorreu um erro.';

  @override
  String get skip => 'Pular';

  @override
  String get skipIntro => 'Pular abertura';

  @override
  String get skipOutro => 'Pular encerramento';

  @override
  String get skipRecap => 'Pular resumo';

  @override
  String get goLive => 'Ao Vivo';

  @override
  String get dismiss => 'Fechar';

  @override
  String get trying => 'Tentando';

  @override
  String get failed => 'Falhou';

  @override
  String get selected => 'Selecionado';

  @override
  String get playing => 'Reproduzindo';

  @override
  String get pending => 'Pendente';

  @override
  String get openSubtitles => 'OpenSubtitles';

  @override
  String get subDl => 'SubDL';

  @override
  String get subSource => 'SubSource';

  @override
  String get unmeteredQualityPreference =>
      'Preferência de qualidade no Wi-Fi ou cabo';

  @override
  String get mobileQualityPreference => 'Preferência de qualidade móvel';

  @override
  String get anyNoPreference => 'Qualquer (sem preferência)';

  @override
  String get accounts => 'Contas';

  @override
  String get connectionFailed => 'Falha na conexão';

  @override
  String get username => 'Nome de usuário';

  @override
  String get password => 'Senha';

  @override
  String get apiKey => 'Chave API';

  @override
  String get email => 'E-mail';

  @override
  String get openSubtitlesAuthSubtitle =>
      'Insira suas credenciais para limites maiores e legendas sem anúncios.';

  @override
  String get subDlAuthSubtitle =>
      'Insira sua chave API do SubDL diretamente ou obtenha-a usando suas credenciais.';

  @override
  String get subSourceAuthSubtitle =>
      'O SubSource funciona por padrão, mas você pode adicionar uma chave API oficial para maior confiabilidade.';

  @override
  String get qualityNotGuaranteed =>
      'A qualidade não é garantida. As fontes são ordenadas por esta preferência, e as que oferecem várias qualidades são reproduzidas nela ou na mais próxima abaixo. Tudo depende do que o provedor oferece.';

  @override
  String get keepSourcesOriginalOrder => 'Manter ordem original das fontes';

  @override
  String get openLink => 'Abrir link';

  @override
  String get diagnostics => 'Diagnóstico';

  @override
  String get viewLogs => 'Ver registros';

  @override
  String get viewLogsSubtitle => 'Ver atividade e erros da aplicação';

  @override
  String get clearCache => 'Limpar cache de imagens e vídeos';

  @override
  String get clearCacheSubtitle =>
      'Libera o espaço ocupado por imagens e vídeos em cache';

  @override
  String get clearCacheDialogTitle => 'Limpar o cache?';

  @override
  String get clearCacheDialogContent =>
      'As imagens e os vídeos em cache serão excluídos. Seus downloads, suas configurações, seu histórico e suas extensões ficam.';

  @override
  String get clearCacheNow => 'Limpar cache';

  @override
  String get cacheCleared => 'Cache limpo';

  @override
  String get calculating => 'Calculando…';

  @override
  String get playerControls => 'Controles do player';

  @override
  String get playerControlsSubtitle => 'Mostrar ou ocultar os botões do player';

  @override
  String get showPip => 'Botão de picture-in-picture';

  @override
  String get showResize => 'Botão de tamanho';

  @override
  String get showRotate => 'Botão de girar';

  @override
  String get showPlaybackSpeed => 'Botão de velocidade de reprodução';

  @override
  String get showVolume => 'Botão de volume';

  @override
  String get showEpisodeNavigation => 'Botões de episódio anterior e próximo';

  @override
  String get playerNothingToPlay => 'Nada para reproduzir.';

  @override
  String playerCouldNotLoadSources(String error) {
    return 'Não foi possível carregar as fontes: $error';
  }

  @override
  String get playerResolutionCancelled => 'Cancelado.';

  @override
  String get playerNoStreamsFound => 'Nenhuma fonte encontrada.';

  @override
  String get playerDrmWidevine =>
      'Esta fonte usa o DRM Widevine, que exige um módulo de licença que este player não tem.';

  @override
  String get playerDrmPlayReady =>
      'Esta fonte usa o DRM PlayReady, que exige um módulo de licença que este player não tem.';

  @override
  String get playerDrmLicenceServer =>
      'Esta fonte precisa de uma chave de descriptografia de um servidor de licenças, e o servidor não enviou nenhuma válida.';

  @override
  String get playerDrmUnknown =>
      'Esta fonte é criptografada, e nenhuma chave de descriptografia válida foi recebida.';

  @override
  String playerPlaybackFailed(String error) {
    return 'Falha na reprodução: $error';
  }

  @override
  String playerNoSourcesPlayable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Nenhuma das $count fontes pôde ser reproduzida.',
      one: 'A única fonte não pôde ser reproduzida.',
    );
    return '$_temp0';
  }

  @override
  String playerNoSourcesPlayableWithReason(int count, String reason) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Nenhuma das $count fontes pôde ser reproduzida: $reason',
      one: 'A única fonte não pôde ser reproduzida: $reason',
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
    return '$connected/$total pares · $speed · $loaded baixados';
  }

  @override
  String get playerReasonTorrentNotPrepared =>
      'não foi possível preparar o torrent';

  @override
  String get playerReasonNoPlayableAddress =>
      'a fonte não tem um endereço válido';

  @override
  String get playerReasonLiveFeedDropped =>
      'a transmissão ao vivo caiu várias vezes';

  @override
  String get playerReasonStreamEndedEarly => 'o vídeo terminou antes da hora';

  @override
  String get playerReasonPlaybackError => 'erro de reprodução';

  @override
  String get playerReasonSourceStoppedResponding =>
      'a fonte parou de responder';

  @override
  String get playerReasonSourceNeverStarted => 'a fonte não chegou a começar';

  @override
  String get playerReasonNetworkDropped => 'a rede caiu';

  @override
  String get playerSourceReachable => 'Acessível';

  @override
  String get playerReasonStreamEndedBeforePlaying =>
      'o vídeo terminou antes de começar';

  @override
  String playerFinished(String title) {
    return 'Você terminou “$title”';
  }

  @override
  String get playerReconnecting => 'Reconectando…';

  @override
  String get playerWaitingForNetwork => 'Aguardando a rede…';

  @override
  String get torrentStats => 'Estatísticas do torrent';

  @override
  String get original => 'Original';

  @override
  String playerTrackNumber(int id) {
    return 'Faixa $id';
  }

  @override
  String get subtitleDelay => 'Atraso das legendas';

  @override
  String get playerSourceRestoredPrevious =>
      'Essa fonte não pôde ser reproduzida. A anterior foi restaurada.';

  @override
  String get playerTorrentFileNotReady =>
      'Esse arquivo ainda não está pronto para reproduzir.';

  @override
  String get torrentFiles => 'Arquivos do torrent';

  @override
  String get audio => 'Áudio';

  @override
  String get noAudioTracksReported => 'Nenhuma faixa de áudio detectada';

  @override
  String get loadSubtitleFile => 'Carregar arquivo de legenda';

  @override
  String get searchSubtitlesOnline => 'Pesquisar on-line';

  @override
  String get subtitleLanguage => 'Idioma das legendas';

  @override
  String subtitleSearchFailed(String error) {
    return 'Falha na pesquisa: $error';
  }

  @override
  String get subtitleSearchPrompt =>
      'Pesquise um título para encontrar legendas para ele.';

  @override
  String get noSubtitlesFoundTryAnother =>
      'Nenhuma legenda encontrada. Tente outro título ou idioma, ou verifique a conexão.';

  @override
  String get seedsPeers => 'Sementes / Pares';

  @override
  String get subtitleAppearanceNote =>
      'As mudanças aparecem na hora. Durante um vídeo, você também pode fazê-las em Estilo das legendas, na aba Legendas do player.';

  @override
  String get textSize => 'Tamanho do texto';

  @override
  String get subtitleTextColour => 'Cor do texto';

  @override
  String get resetSubtitleAppearance => 'Redefinir a aparência das legendas';

  @override
  String get resetSubtitleAppearanceSubtitle =>
      'Volta ao texto branco no tamanho 22';

  @override
  String get subtitlePreviewSample =>
      'Vovô já põe à irmã Ângela três cafés e açaí';

  @override
  String get colorWhite => 'Branco';

  @override
  String get colorYellow => 'Amarelo';

  @override
  String get colorCyan => 'Ciano';

  @override
  String get colorGreen => 'Verde';

  @override
  String get colorMagenta => 'Magenta';

  @override
  String get colorRed => 'Vermelho';

  @override
  String get colorBlack => 'Preto';

  @override
  String get colorDarkGrey => 'Cinza-escuro';

  @override
  String get subtitleStyle => 'Estilo das legendas';

  @override
  String get subtitleBackgroundOpacity => 'Opacidade do fundo';

  @override
  String get subtitleOutline => 'Contorno';

  @override
  String get subtitleOutlineNone => 'Nenhum';

  @override
  String get subtitleOutlineThin => 'Fino';

  @override
  String get subtitleOutlineNormal => 'Normal';

  @override
  String get subtitleOutlineThick => 'Grosso';

  @override
  String get subtitlePosition => 'Posição';

  @override
  String get subtitlePositionBottom => 'Embaixo';

  @override
  String subtitlePositionRaised(int percent) {
    return '+$percent%';
  }

  @override
  String get subtitleBold => 'Negrito';

  @override
  String get subtitleFont => 'Fonte do texto';

  @override
  String get subtitleFontDefault => 'Padrão';

  @override
  String get subtitleFontSerif => 'Com serifa';

  @override
  String get subtitleFontMonospace => 'Monoespaçada';

  @override
  String get subtitleTextOpacity => 'Opacidade do texto';

  @override
  String subtitlePercent(int percent) {
    return '$percent%';
  }

  @override
  String get subtitleEncoding => 'Codificação';

  @override
  String get subtitleEncodingAuto => 'Automática';

  @override
  String get subtitleEncodingCentralEuropean => 'Centro-europeia';

  @override
  String get subtitleEncodingCyrillic => 'Cirílica';

  @override
  String get subtitleEncodingWestern => 'Ocidental';

  @override
  String get subtitleEncodingGreek => 'Grega';

  @override
  String get subtitleEncodingTurkish => 'Turca';

  @override
  String get subtitleEncodingHebrew => 'Hebraica';

  @override
  String get subtitleEncodingArabic => 'Árabe';

  @override
  String get subtitleEncodingBaltic => 'Báltica';

  @override
  String get subtitleEncodingVietnamese => 'Vietnamita';

  @override
  String get stepperDecrease => 'Diminuir';

  @override
  String get stepperIncrease => 'Aumentar';

  @override
  String get playerNowPlaying => 'Reproduzindo agora';

  @override
  String get playerQualityFilterDropped =>
      'Nada corresponde à sua preferência de qualidade, então todas as fontes são mostradas.';

  @override
  String playerSeeders(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sementes',
      one: '$count semente',
    );
    return '$_temp0';
  }

  @override
  String get playerFiles => 'Arquivos';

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
  String get audioDelay => 'Atraso do áudio';

  @override
  String get subtitleSearchTitleFallback =>
      'Nada foi encontrado pelo ID deste título. Mostrando resultados pelo nome.';

  @override
  String get subtitleSearchSeasonFallback =>
      'Não há legendas para este episódio. Estas são da temporada inteira, então confira o número do episódio no nome do arquivo.';

  @override
  String get sourcesSearching => 'Pesquisando nos scrapers…';

  @override
  String get sourcesEmptyFiltered =>
      'Nenhuma fonte corresponde aos filtros atuais.';

  @override
  String get sourcesEmptyAllFailed =>
      'Todos os scrapers falharam. Verifique sua conexão ou atualize os scrapers.';

  @override
  String sourcesEmptySomeFailed(int failed, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      failed,
      locale: localeName,
      other: '$failed de $total scrapers falharam.',
      one: '$failed de $total scrapers falhou.',
    );
    return 'Nenhuma fonte encontrada. $_temp0';
  }

  @override
  String get sourcesEmptyNothingFound =>
      'Nenhum dos seus scrapers tem este título.';

  @override
  String get subtitleDefault => 'Legendas por padrão';

  @override
  String get subtitleDefaultAuto => 'Automático';

  @override
  String get subtitleDefaultAutoDetail =>
      'O vídeo começa com a legenda que a fonte seleciona, de preferência no seu idioma de legendas, se houver.';

  @override
  String get subtitleDefaultOffDetail =>
      'O vídeo começa sem legenda. Você pode ativar uma no menu Legendas do player.';

  @override
  String get audioLanguage => 'Idioma do áudio';

  @override
  String get audioLanguageAuto => 'Automático';

  @override
  String get audioLanguageAutoDetail =>
      'O vídeo começa com o áudio que a fonte seleciona.';

  @override
  String get networkBuffer => 'Buffer de rede';

  @override
  String playerGettingLinks(String plugin) {
    return 'Obtendo fontes de $plugin…';
  }

  @override
  String get playerSourceChecking => 'Verificando…';

  @override
  String get playerSourceOpening => 'Abrindo…';

  @override
  String get playerSourceNotChecked => 'Não verificada';

  @override
  String get playerReasonNoAnswer => 'o link não respondeu';

  @override
  String get playerSourceUnplayable => 'Não reproduz';

  @override
  String get playerSourceCannotSeek => 'Só do início';

  @override
  String get playerSourceNotVideo => 'Não é um vídeo';

  @override
  String get nuvioPlugins => 'Plugins do Nuvio';

  @override
  String get stremioAddons => 'Complementos Stremio';

  @override
  String get addonSourcesSearchTooltip => 'Pesquisar nas fontes';

  @override
  String get addonSourcesCloseSearchTooltip => 'Fechar pesquisa';

  @override
  String get addonSourcesSearchHint => 'Complemento, provedor, qualidade…';

  @override
  String get cloudStream => 'CloudStream';

  @override
  String get searchTagSkyStream => 'SkyStream';

  @override
  String get searchTagStremio => 'Stremio';

  @override
  String get searchTagNuvio => 'Nuvio';

  @override
  String get cloudStreamExtensions => 'Extensões do CloudStream';

  @override
  String get cloudStreamExtensionsSubtitle =>
      'Instale e gerencie extensões do CloudStream (.cs3)';

  @override
  String get cloudStreamOn =>
      'Os provedores das extensões instaladas aparecem em Início, na pesquisa e na lista de provedores.';

  @override
  String get cloudStreamOff =>
      'Desativado: nenhuma extensão do CloudStream é carregada, e os provedores delas não aparecem em lugar nenhum. Nada é desinstalado.';

  @override
  String cloudStreamUpdatesAvailable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count atualizações disponíveis',
      one: '$count atualização disponível',
    );
    return '$_temp0';
  }

  @override
  String get cloudStreamRemove => 'Remover';

  @override
  String cloudStreamProviders(String names) {
    return 'Provedores: $names';
  }

  @override
  String get cloudStreamUpdate => 'Atualizar';

  @override
  String cloudStreamUninstalled(String name) {
    return 'Removido: $name';
  }

  @override
  String get clearanceVerify => 'Verificar';

  @override
  String checksCheckingAll(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Verificando $count sites automaticamente…',
      one: 'Verificando $count site automaticamente…',
    );
    return '$_temp0';
  }

  @override
  String checksNeedYou(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sites precisam de você',
      one: '$count site precisa de você',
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
    return '$count em verificação';
  }

  @override
  String checksFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count não puderam ser verificados',
      one: '$count não pôde ser verificado',
    );
    return '$_temp0';
  }

  @override
  String checksOpening(String site) {
    return 'Abrindo a verificação de $site…';
  }

  @override
  String get checksVerifyAll => 'Verificar todos';

  @override
  String get checksShow => 'Mostrar os sites';

  @override
  String get checksHide => 'Ocultar os sites';

  @override
  String get checkStateNeedsYou => 'Precisa de uma verificação rápida sua';

  @override
  String get checkStateCleared => 'Verificado';

  @override
  String get checkStateSearchingAgain => 'Verificado · pesquisando de novo…';

  @override
  String get checkStateUnreachable => 'Não foi possível acessar o site';

  @override
  String get checkStateBlocked => 'Bloqueado pelo site; tente sem VPN';

  @override
  String checkStateSentElsewhere(String host) {
    return 'O site leva o navegador para $host; talvez a extensão precise ser atualizada';
  }

  @override
  String get checkStateStillNotCleared => 'Verificação ainda pendente';

  @override
  String get checkStateOutdated =>
      'Atualize o Android System WebView para passar na verificação deste site';

  @override
  String get checkStateTooOld =>
      'O navegador deste dispositivo é antigo demais para a verificação deste site';

  @override
  String get checkStateIneffective =>
      'A verificação deu certo, mas este site ainda recusa o SkyStream. Tente novamente em alguns minutos.';

  @override
  String get checkStateKeepsAsking =>
      'Este site pede a verificação toda hora. Tente mais tarde ou sem VPN.';

  @override
  String get checkUpdateWebView => 'Atualizar';

  @override
  String get checkAskAgain => 'Perguntar de novo';

  @override
  String get checkQuietNote => 'Não abre automaticamente';

  @override
  String checkMovedFrom(String site) {
    return 'antes era $site';
  }

  @override
  String get checkCloudStreamExtension => 'Uma extensão do CloudStream';

  @override
  String checkLineChecking(String site, int seconds) {
    return 'Verificando $site automaticamente… $seconds s';
  }

  @override
  String checkLineNeedsYou(String site) {
    return '$site precisa de uma verificação rápida';
  }

  @override
  String get extensionSheetCantShow =>
      'Esta parte ainda não pode ser mostrada no SkyStream.';

  @override
  String get extensionSheetClose => 'Fechar';

  @override
  String get extensionSheetForceClose => 'Forçar fechamento';

  @override
  String get extensionSheetMore => 'Mais';

  @override
  String extensionSheetError(String error) {
    return 'A extensão não aceitou isso: $error';
  }

  @override
  String get extensionSheetFieldHint => 'Digite aqui';

  @override
  String get extensionCopied => 'Copiado';

  @override
  String get extensionOpenLink => 'Abrir link';

  @override
  String get swipeAgainToBoost =>
      'Deslize para cima de novo para passar de 100%';

  @override
  String get showStatusOngoing => 'Em exibição';

  @override
  String get showStatusCompleted => 'Finalizado';

  @override
  String get comingSoon => 'Em breve';

  @override
  String episodeAirsOn(String date) {
    return 'Estreia em $date';
  }

  @override
  String seasonNumberAndName(Object number, String name) {
    return 'Temporada $number: $name';
  }

  @override
  String castLine(String names) {
    return 'Elenco: $names';
  }

  @override
  String get actorRoleMain => 'Principal';

  @override
  String get actorRoleSupporting => 'Coadjuvante';

  @override
  String get actorRoleBackground => 'Figurante';

  @override
  String get playerQuality => 'Qualidade';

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
      'Dimensionado para cada vídeo pela taxa de bits dele e pela memória deste dispositivo.';

  @override
  String get devQoeLog => 'Registro de QoE';

  @override
  String get devQoeLogSubtitle =>
      'Grava os tempos de reprodução no registro do app';

  @override
  String get playerGoLive => 'Ir para o ao vivo';

  @override
  String playerBehindLive(String time) {
    return '$time atrás do ao vivo';
  }

  @override
  String devDisplayReadout(int width, int height, String ratio) {
    return 'Tela: $width × $height dp a $ratio×';
  }

  @override
  String get windowMinimize => 'Minimizar';

  @override
  String get windowMaximize => 'Maximizar';

  @override
  String get windowRestore => 'Restaurar';

  @override
  String get windowStayOnTop => 'Sempre no topo';

  @override
  String get menuWindow => 'Janela';

  @override
  String get menuStayOnTop => 'Sempre no Topo';

  @override
  String get menuDisableStayOnTop => 'Desativar Sempre no Topo';

  @override
  String get migrationTitle => 'Atualizando sua biblioteca';

  @override
  String get migrationBody =>
      'Isso acontece uma vez depois de uma atualização. Seu histórico, seus favoritos, seus downloads e suas configurações continuam com você.';

  @override
  String migrationProgress(int step, int steps) {
    return 'Etapa $step de $steps';
  }

  @override
  String get migrationStalled =>
      'A atualização da sua biblioteca não terminou nas duas últimas vezes.';

  @override
  String get storageNewerTitle =>
      'Esta biblioteca é de uma versão mais nova do SkyStream';

  @override
  String get storageNewerBody =>
      'Instale a versão mais recente do SkyStream para abri-la. Nada foi alterado neste dispositivo.';

  @override
  String get safeStartNotice =>
      'O SkyStream iniciou sem extensões depois de duas falhas ao iniciar.';

  @override
  String get extensionsOffThisLaunch =>
      'As extensões estão desativadas desta vez, porque o app não iniciou direito. Elas voltam a carregar na próxima vez.';

  @override
  String get checkForUpdates => 'Verificar atualizações';

  @override
  String get addAddon => 'Adicionar complemento';

  @override
  String get switchOn => 'Ativar';

  @override
  String get switchOff => 'Desativar';

  @override
  String get catalogLastCheckFailed =>
      'A última verificação de atualizações falhou';

  @override
  String get catalogErrorNotARepository =>
      'Esse endereço não é de um repositório';

  @override
  String get catalogErrorUnreachable => 'Não foi possível acessar';

  @override
  String get catalogErrorNeedsPerson =>
      'O site pede uma verificação: abra-o para concluí-la';

  @override
  String get catalogErrorTooLarge => 'Grande demais para carregar';

  @override
  String get catalogErrorBadArchive => 'O download não é um plugin válido';

  @override
  String get catalogErrorIncompatible => 'Não funciona com esta versão do app';

  @override
  String get catalogErrorAlreadyAdded => 'Já foi adicionado';

  @override
  String get catalogErrorSystemOff => 'Ative o CloudStream primeiro';

  @override
  String get catalogErrorNotListed => 'Não está mais na lista do repositório';

  @override
  String get catalogErrorNameClash =>
      'Dois dos scrapers têm o mesmo nome de arquivo';

  @override
  String get catalogErrorUnexpected => 'Algo deu errado';

  @override
  String get repositoryGeneric => 'Repositório';

  @override
  String get addonGeneric => 'Complemento';

  @override
  String extensionsNewRepositoriesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count novos repositórios',
      one: '$count novo repositório',
    );
    return '$_temp0';
  }

  @override
  String get searchNoExtensions => 'Adicione extensões para pesquisar nelas';

  @override
  String get searchSectionLoadFailed => 'Não foi possível carregar';

  @override
  String get extensionFailedTimeout => 'Demorou demais para responder';

  @override
  String get extensionFailedCheck => 'O site pede uma verificação';

  @override
  String get extensionFailedOffline => 'Não foi possível conectar';

  @override
  String get extensionCutShort => 'Parou antes de responder';

  @override
  String get titleMissing =>
      'A extensão deste título não está instalada ou está desativada';

  @override
  String get titleExtensionFailed => 'A extensão deste título não carregou';

  @override
  String get titleWaiting => 'Aguardando a extensão deste título carregar';

  @override
  String get titleNotDescribed =>
      'Nenhum complemento conseguiu descrever este título';

  @override
  String get noStreamsFound => 'Nenhuma fonte encontrada';

  @override
  String get checkingDebrid => 'Consultando o debrid…';

  @override
  String get titleNeedsTmdbKey => 'Este título precisa de uma chave do TMDB';

  @override
  String get titleTmdbKeyRefused => 'O TMDB recusou a chave';

  @override
  String get titleNoDetails => 'Não há detalhes deste título';

  @override
  String get titleNotLinked =>
      'Este anime não está vinculado ao TMDB, então não é possível encontrar fontes';

  @override
  String get gridEmpty => 'Nada para mostrar aqui';

  @override
  String get gridLoadFailed => 'Não foi possível carregar esta lista';

  @override
  String get gridMoreFailed => 'Não foi possível carregar mais';

  @override
  String get gridUnavailable => 'Esta lista não está disponível';

  @override
  String get chooseProvider => 'Escolher provedor';

  @override
  String get homeFirstRunTitle =>
      'Adicione um provedor para começar a assistir';

  @override
  String get homeFirstRunBody =>
      'O SkyStream não inclui nenhum conteúdo. Ele vem dos provedores, nos repositórios que você adiciona.';

  @override
  String get homeStepAddRepository => 'Adicione um repositório';

  @override
  String get homeStepInstallProvider => 'Instale um provedor';

  @override
  String get homeSelectBody =>
      'Escolha um provedor para preencher o Início ou instale um em Extensões.';

  @override
  String get homeNothingTitle => 'Nada no Início';

  @override
  String get homeNothingBody =>
      'Nenhum provedor aparece aqui. Escolha um ou encontre algo em Explorar.';

  @override
  String get exploreTitles => 'Explorar títulos';

  @override
  String homeUnavailableTitle(String provider) {
    return '$provider não está disponível';
  }

  @override
  String get homeUnavailableBody =>
      'Talvez tenha sido removido ou desativado, ou não tenha carregado. Continua escolhido para o Início.';

  @override
  String homeLoadFailedTitle(String provider) {
    return 'Não foi possível carregar $provider';
  }

  @override
  String get youreOffline => 'Você está off-line';

  @override
  String get wifiSignInTitle => 'Esta rede Wi-Fi pede login';

  @override
  String get wifiSignInBody => 'Nada carrega até você fazer login.';

  @override
  String get wifiSignInOpen => 'Fazer login no Wi-Fi';

  @override
  String get wifiSignInNotOpened =>
      'Não foi possível abrir a página de login. Abra as configurações de Wi-Fi do dispositivo.';

  @override
  String homeProviderEmpty(String provider) {
    return '$provider não tem nada para mostrar';
  }

  @override
  String get homeOfflineSaved => 'Off-line · títulos da última vez';

  @override
  String get homeUpdateFailedSaved =>
      'Falha ao atualizar · títulos da última vez';

  @override
  String get homeOneProviderAtATime => 'O Início mostra um provedor por vez';

  @override
  String get homeShowNothing => 'Não mostrar nada no Início';

  @override
  String get searchProviders => 'Pesquisar provedores';

  @override
  String get addToBookmarks => 'Adicionar aos favoritos';

  @override
  String get removeFromBookmarks => 'Remover dos favoritos';

  @override
  String get bookmarkAddFailed => 'Não foi possível adicionar aos favoritos';

  @override
  String get moreOptions => 'Mais opções';

  @override
  String get keyHintEnter => 'Enter';

  @override
  String get keyHintDelete => 'Del';

  @override
  String homeSlidePosition(int number, int count) {
    return '$number de $count';
  }

  @override
  String get homePauseSlideshow => 'Pausar apresentação';

  @override
  String get homePlaySlideshow => 'Retomar apresentação';

  @override
  String get homeMoreInfo => 'Mais informações';

  @override
  String get viewDetailsAction => 'Ver detalhes';

  @override
  String get clearWatchHistoryTitle => 'Limpar o histórico de visualização?';

  @override
  String get clearWatchHistoryBody =>
      'Isso remove do Histórico e de Continuar Assistindo tudo o que você assistiu. Os favoritos e os downloads ficam.';

  @override
  String homeMinutesLeft(int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: 'Restam $minutes min',
      one: 'Resta $minutes min',
    );
    return '$_temp0';
  }

  @override
  String get homeLiveChannel => 'Canal ao vivo';

  @override
  String get removeFromHistoryAction => 'Remover do histórico';

  @override
  String get removeFromTraktAction => 'Remover do Trakt';

  @override
  String get syncedFromTrakt => 'Sincronizado do Trakt';

  @override
  String removeFromTraktTitle(String title) {
    return 'Remover “$title” do Trakt?';
  }

  @override
  String get removeFromTraktBody =>
      'Isso remove o progresso deste título da sua conta do Trakt, em todos os dispositivos sincronizados com ela. O histórico deste dispositivo fica.';

  @override
  String get syncedRemoveFailed => 'Não foi possível remover do Trakt';

  @override
  String searchResultsFor(String query) {
    return 'Resultados para “$query”';
  }

  @override
  String get searchScopeAll => 'Todos os provedores';

  @override
  String searchOnlyProvider(String provider) {
    return 'Só $provider';
  }

  @override
  String get searchClearQuery => 'Limpar pesquisa';

  @override
  String get searchChipPending => '…';

  @override
  String get searchChipNone => '· nada';

  @override
  String get searchChipFailed => 'falhou';

  @override
  String get searchChipFailedRetry => 'falhou · Repetir';

  @override
  String searchChipCutShortRetry(int count) {
    return '$count · Repetir';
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
    return '$provider, pesquisando';
  }

  @override
  String searchChipLabelNone(String provider) {
    return '$provider, nada encontrado';
  }

  @override
  String searchChipLabelFailed(String provider) {
    return '$provider, falha na pesquisa';
  }

  @override
  String searchChipLabelFailedRetry(String provider) {
    return '$provider, falha na pesquisa. Tentar novamente';
  }

  @override
  String searchChipLabelCutShortRetry(String provider, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count resultados',
      one: '$count resultado',
    );
    return '$provider, $_temp0 até agora. Tentar novamente';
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
  String get searchTypeLive => 'Ao vivo';

  @override
  String searchHitCaption(String type, String year) {
    return '$type · $year';
  }

  @override
  String get searchIdleTitle => 'Pesquise nos seus provedores';

  @override
  String searchNoResultsFor(String query) {
    return 'Nenhum resultado para “$query”';
  }

  @override
  String get searchAllProviders => 'Pesquisar em todos';

  @override
  String get searchFailedTitle => 'A pesquisa não funcionou';

  @override
  String get searchSuggestions => 'Sugestões';

  @override
  String get searchClearRecents => 'Limpar';

  @override
  String get searchClearRecentsTitle => 'Limpar as pesquisas recentes?';

  @override
  String get searchClearRecentsBody =>
      'Elas são limpas em Pesquisar e também na pesquisa de Explorar.';

  @override
  String searchFillSuggestion(String title) {
    return 'Colocar “$title” no campo de pesquisa';
  }

  @override
  String get clearRecentSearches => 'Limpar pesquisas recentes';

  @override
  String get searchBackClears => 'Voltar limpa a pesquisa';

  @override
  String get letterGridSpace => 'Espaço';

  @override
  String get letterGridBackspace => 'Apagar';

  @override
  String get letterGridKeyboard => 'Teclado do sistema';

  @override
  String get exploreFilters => 'Filtros';

  @override
  String exploreFiltersActive(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ativos',
      one: '$count ativo',
    );
    return 'Filtros, $_temp0';
  }

  @override
  String get exploreGenre => 'Gênero';

  @override
  String get exploreYear => 'Ano';

  @override
  String get exploreRating => 'Nota';

  @override
  String get exploreTitleLanguage => 'Idioma do título';

  @override
  String get exploreAnyGenre => 'Qualquer gênero';

  @override
  String get exploreAnyYear => 'Qualquer ano';

  @override
  String get exploreAnyRating => 'Qualquer nota';

  @override
  String exploreRatingAtLeast(int rating) {
    return '$rating+ estrelas';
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
  String get exploreClear => 'Limpar';

  @override
  String get exploreDone => 'Concluir';

  @override
  String get exploreRemoveFilter => 'Remover filtro';

  @override
  String get exploreTitleRomaji => 'Romaji';

  @override
  String get exploreTitleNative => 'Nativo';

  @override
  String get exploreTrendingTvShows => 'Séries em alta';

  @override
  String get exploreAiringToday => 'No ar hoje';

  @override
  String get exploreAnimeTrending => 'Em alta agora';

  @override
  String get exploreAnimeAiredRecently => 'Estreias recentes';

  @override
  String get exploreAnimeTopSeason => 'Destaques da temporada';

  @override
  String get exploreAnimeBestLastSeason => 'O melhor da temporada passada';

  @override
  String get exploreNeedsTmdbKey =>
      'A página Explorar precisa de uma chave do TMDB';

  @override
  String get exploreNeedsTmdbKeyHint =>
      'Os filmes e as séries vêm do TMDB. Anime e Stremio não precisam de chave.';

  @override
  String get exploreRowFailed => 'Não foi possível carregar esta lista';

  @override
  String get exploreLoadFailed => 'Não foi possível carregar Explorar';

  @override
  String exploreRated(String score) {
    return '★ $score';
  }

  @override
  String get titleTmdbUnreachable =>
      'O TMDB não responde, então não é possível encontrar fontes';

  @override
  String get sourcesCached => 'Em cache';

  @override
  String get sourcesOpensApp => 'Em outro app';

  @override
  String get libraryHistory => 'Histórico';

  @override
  String get libraryNoDownloadsHint =>
      'Os filmes e episódios que você baixar são reproduzidos aqui, mesmo off-line.';

  @override
  String get libraryNoBookmarks => 'Nenhum favorito ainda';

  @override
  String get libraryNoBookmarksHint =>
      'Adicione um título aos favoritos na página dele e ele aparece aqui.';

  @override
  String get libraryNoHistory => 'Nada aqui ainda';

  @override
  String get libraryNoHistoryHint => 'O que você assistir aparece aqui.';

  @override
  String get libraryDownloadsFailed =>
      'Não foi possível carregar seus downloads';

  @override
  String get libraryBookmarksFailed =>
      'Não foi possível carregar seus favoritos';

  @override
  String get libraryHistoryFailed => 'Não foi possível carregar seu histórico';

  @override
  String get bookmark => 'Favorito';

  @override
  String get settingsFullScreenLine =>
      'O app ocupa a tela inteira e o player usa o layout de TV, ideal para um computador ligado à televisão.';

  @override
  String get settingsGeneralLine => 'Idioma, aba inicial, histórico';

  @override
  String get settingsSystemDefault => 'Padrão do sistema';

  @override
  String get settingsWatchHistoryOn => 'Usado para Continuar Assistindo';

  @override
  String get searchChipSiteCheck => 'verificação';

  @override
  String searchChipLabelSiteCheck(String provider) {
    return '$provider, aguardando a verificação do site';
  }

  @override
  String get searchCheckStateChecking => 'Verificando automaticamente…';

  @override
  String get searchCheckStateOpening => 'Abrindo a verificação…';

  @override
  String get sourcesOpen => 'Abrir';

  @override
  String get sourcesPeerToPeer => 'P2P';

  @override
  String extensionFailedBlocked(String host) {
    return '$host bloqueou esta conexão; tente sem VPN';
  }

  @override
  String extensionFailedHttp(String host, String status) {
    return '$host respondeu com o erro $status';
  }

  @override
  String get extensionNotHandled => 'Não aceita este tipo de título';

  @override
  String sourcesOfSystem(String system) {
    return 'Fontes do $system';
  }

  @override
  String get sourcesAsking => 'Consultando complementos…';

  @override
  String get sourcesSearchingLinks => 'Procurando fontes…';

  @override
  String sourcesFromAddons(int links, int addons) {
    String _temp0 = intl.Intl.pluralLogic(
      links,
      locale: localeName,
      other: '$links fontes',
      one: '$links fonte',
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
      other: '$count fontes encontradas',
      one: '$count fonte encontrada',
      zero: '$count fontes encontradas',
    );
    return '$_temp0';
  }

  @override
  String sourcesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count fontes',
      one: '$count fonte',
    );
    return '$_temp0';
  }

  @override
  String sourcesCountUnavailable(int count, int unavailable) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count fontes',
      one: '$count fonte',
    );
    String _temp1 = intl.Intl.pluralLogic(
      unavailable,
      locale: localeName,
      other: '$unavailable indisponíveis',
      one: '$unavailable indisponível',
    );
    return '$_temp0, $_temp1';
  }

  @override
  String sourcesWorking(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count funcionam',
      one: '$count funciona',
    );
    return '$_temp0';
  }

  @override
  String sourcesWorkingUnavailable(int working, int unavailable) {
    String _temp0 = intl.Intl.pluralLogic(
      working,
      locale: localeName,
      other: '$working funcionam',
      one: '$working funciona',
    );
    String _temp1 = intl.Intl.pluralLogic(
      unavailable,
      locale: localeName,
      other: '$unavailable indisponíveis',
      one: '$unavailable indisponível',
    );
    return '$_temp0, $_temp1';
  }

  @override
  String sourcesUnavailable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count indisponíveis',
      one: '$count indisponível',
    );
    return '$_temp0';
  }

  @override
  String get sourcesTopPick => 'Melhor opção';

  @override
  String sourcesReady(int count) {
    return 'Prontas para reproduzir ($count)';
  }

  @override
  String get sourcesTested => 'Testadas';

  @override
  String get sourcesDirect => 'Diretas';

  @override
  String get sourcesNoneForTitle => 'Nenhuma fonte para este título';

  @override
  String get sourcesWaiting => 'Aguardando…';

  @override
  String sourcesBlocked(int status) {
    return 'Bloqueada ($status)';
  }

  @override
  String sourcesNotFound(int status) {
    return 'Não encontrada ($status)';
  }

  @override
  String get sourcesUnreachable => 'Inacessível';

  @override
  String get sourcesTimedOut => 'Demorou demais';

  @override
  String get sourcesClearFilters => 'Limpar filtros';

  @override
  String get sourcesEmptyNoneOn =>
      'Nenhum complemento ou scraper que encontre fontes está ativado. Adicione um em Extensões.';

  @override
  String get sourcesEmptyNoId =>
      'Este título não tem ID do TMDB nem do IMDb, então não é possível encontrar fontes';

  @override
  String get sourcesEmptyNotHandledAddons =>
      'Nenhum dos seus complementos tem fontes para este tipo de título.';

  @override
  String get sourcesEmptyNotHandledScrapers =>
      'Nenhum dos seus scrapers tem fontes para este tipo de título.';

  @override
  String get sourcesEmptyNotHandledBoth =>
      'Nenhum dos seus complementos ou scrapers tem fontes para este tipo de título.';

  @override
  String get sourcesEmptyNothingFoundAddons =>
      'Nenhum complemento encontrou fontes para este título.';

  @override
  String get sourcesEmptyNothingFoundBoth =>
      'Nenhum complemento ou scraper encontrou fontes para este título.';

  @override
  String get sourcesEmptyAllFailedAddons =>
      'Todos os complementos falharam. Verifique sua conexão ou atualize os complementos.';

  @override
  String get sourcesEmptyAllFailedBoth =>
      'Todos os complementos e scrapers falharam. Verifique sua conexão ou atualize as extensões.';

  @override
  String sourcesEmptySomeFailedAddons(int failed, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      failed,
      locale: localeName,
      other: '$failed de $total complementos falharam.',
      one: '$failed de $total complementos falhou.',
    );
    return 'Nenhuma fonte encontrada. $_temp0';
  }

  @override
  String sourcesEmptySomeFailedBoth(int failed, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      failed,
      locale: localeName,
      other: '$failed de $total complementos e scrapers falharam.',
      one: '$failed de $total complementos e scrapers falhou.',
    );
    return 'Nenhuma fonte encontrada. $_temp0';
  }

  @override
  String get bookmarkRemoved => 'Removido dos favoritos';

  @override
  String get libraryUndo => 'Desfazer';

  @override
  String get libraryCantOpen => 'Este título não pode ser aberto daqui.';

  @override
  String get libraryRemoveFailed =>
      'Não foi possível remover. Tente novamente.';

  @override
  String get libraryStillLoading =>
      'As extensões ainda estão carregando. Tente novamente daqui a pouco.';

  @override
  String get historyTitle => 'Histórico de visualização';

  @override
  String get historyOff =>
      'O histórico está desativado, então nada novo é adicionado.';

  @override
  String get libraryDownloadQueue => 'Fila de downloads';

  @override
  String get libraryInProgress => 'Em andamento';

  @override
  String libraryCountDownloading(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString baixando';
  }

  @override
  String libraryCountQueued(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString na fila';
  }

  @override
  String libraryCountWaiting(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString aguardando';
  }

  @override
  String libraryCountPaused(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString pausados',
      one: '$countString pausado',
    );
    return '$_temp0';
  }

  @override
  String libraryCountFailed(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString falharam',
      one: '$countString falhou',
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
      other: '$countString concluídos',
      one: '$countString concluído',
    );
    return '$_temp0';
  }

  @override
  String get libraryStatusQueued => 'Na fila';

  @override
  String get libraryStatusStarting => 'Iniciando';

  @override
  String get libraryStatusWaiting => 'Aguardando';

  @override
  String get libraryReasonNoSpace => 'Espaço insuficiente';

  @override
  String get libraryReasonConnection => 'A conexão caiu';

  @override
  String get libraryReasonNoAccess => 'Sem acesso à pasta';

  @override
  String get libraryReasonLink => 'O link não funciona mais';

  @override
  String get libraryReasonNoLink => 'Nenhuma fonte encontrada';

  @override
  String get libraryFindsLink => 'Procurando um novo link';

  @override
  String get libraryReasonUnsupported => 'Este tipo não pode ser salvo';

  @override
  String get libraryFileGone =>
      'Arquivo não encontrado. Foi movido ou excluído.';

  @override
  String get libraryFileOutOfReach =>
      'Não foi possível acessar a pasta. O cartão ou a unidade está conectado?';

  @override
  String libraryEpisodeNamed(String number, String name) {
    return '$number: $name';
  }

  @override
  String get libraryShowEpisodes => 'Mostrar episódios';

  @override
  String get libraryHideEpisodes => 'Ocultar episódios';

  @override
  String libraryArrived(String received, String total) {
    return '$received / $total';
  }

  @override
  String libraryArrivedAbout(String received, String total) {
    return '$received / cerca de $total';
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
    return 'Cerca de $size';
  }

  @override
  String get settingsGroupPreferences => 'Preferências';

  @override
  String get settingsGroupApp => 'App';

  @override
  String get settingsSkystreamLine => 'Repositórios e suas extensões';

  @override
  String get settingsNuvioLine => 'Scrapers que encontram fontes';

  @override
  String get settingsStremioLine => 'Catálogos, fontes e legendas';

  @override
  String get settingsAppLine => 'Opções do desenvolvedor';

  @override
  String get settingsAboutLine => 'Desenvolvedor, comunidade, versão';

  @override
  String get settingsNotSaved =>
      'Não foi possível salvar. A mudança vale até você fechar o app.';

  @override
  String get settingsSkystream => 'Provedores do SkyStream';

  @override
  String get settingsApp => 'Dados e desenvolvedor';

  @override
  String sourceNumber(int number) {
    return 'Fonte $number';
  }

  @override
  String get librarySelect => 'Selecionar';

  @override
  String librarySelectedCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString selecionados',
      one: '$countString selecionado',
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

    return '$selectedString de $countString selecionados';
  }

  @override
  String get librarySelectAll => 'Selecionar tudo';

  @override
  String get libraryDeselectAll => 'Desmarcar tudo';

  @override
  String get libraryCancelSelection => 'Cancelar seleção';

  @override
  String get librarySelectDone => 'Concluir';

  @override
  String get libraryDeleteSelected => 'Excluir selecionados';

  @override
  String libraryDeleteCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Excluir $countString';
  }

  @override
  String get libraryDeleteOne => 'Excluir este download?';

  @override
  String libraryDeleteEpisodes(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Excluir $countString episódios?',
      one: 'Excluir $countString episódio?',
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
      other: 'Excluir $countString downloads?',
      one: 'Excluir $countString download?',
    );
    return '$_temp0';
  }

  @override
  String libraryDeleteOneBody(String name) {
    return '“$name” será excluído deste dispositivo.';
  }

  @override
  String libraryDeleteManyBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Eles serão excluídos deste dispositivo.',
      one: 'Ele será excluído deste dispositivo.',
    );
    return '$_temp0';
  }

  @override
  String libraryDeleteFrees(String size) {
    return 'Isso libera $size.';
  }

  @override
  String libraryDeletePartBody(String name) {
    return 'O que já foi baixado de “$name” será excluído.';
  }

  @override
  String libraryDeletePartsBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'A parte já baixada de cada um será excluída.',
      one: 'A parte já baixada será excluída.',
    );
    return '$_temp0';
  }

  @override
  String get libraryRemoveQuestion => 'Remover da lista?';

  @override
  String libraryRemoveGone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Os arquivos não estão mais lá.',
      one: 'O arquivo não está mais lá.',
    );
    return '$_temp0';
  }

  @override
  String libraryRemoveOutOfReach(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Não é possível acessar os arquivos agora, então eles ficam onde estão.',
      one: 'Não é possível acessar o arquivo agora, então ele fica onde está.',
    );
    return '$_temp0';
  }

  @override
  String libraryRefusedOne(String name) {
    return 'Não foi possível excluir “$name”';
  }

  @override
  String libraryRefusedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Não foi possível excluir $count downloads',
      one: 'Não foi possível excluir $count download',
    );
    return '$_temp0';
  }

  @override
  String libraryRefusedBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Os arquivos ficam onde estão. Remover só da lista?',
      one: 'O arquivo fica onde está. Remover só da lista?',
    );
    return '$_temp0';
  }

  @override
  String get libraryKeep => 'Manter';

  @override
  String libraryStayOutOfReach(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count downloads continuam na lista. Não é possível acessar as pastas deles agora.',
      one:
          '$count download continua na lista. Não é possível acessar a pasta dele agora.',
    );
    return '$_temp0';
  }

  @override
  String libraryStayRefused(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count downloads não puderam ser excluídos e continuam na lista.',
      one: '$count download não pôde ser excluído e continua na lista.',
    );
    return '$_temp0';
  }

  @override
  String get libraryRemoveLater =>
      'Ainda não é possível remover. Tente novamente daqui a pouco.';

  @override
  String get libraryDeleted => 'Excluído';

  @override
  String get libraryCancelDownload => 'Cancelar download';

  @override
  String get libraryCancelQuestion => 'Cancelar este download?';

  @override
  String libraryCancelBody(String size) {
    return 'A parte já baixada ($size) será excluída.';
  }

  @override
  String get libraryDownloadFailed => 'O download falhou';

  @override
  String libraryStartFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Não foi possível iniciar $count downloads. Tente novamente.',
      one: 'Não foi possível iniciar o download. Tente novamente.',
    );
    return '$_temp0';
  }

  @override
  String get libraryQueuedHint => 'Vai começar quando outro download terminar.';

  @override
  String get libraryWaits => 'Vai continuar automaticamente.';

  @override
  String get libraryWaitsNetwork =>
      'Sem conexão. Vai continuar automaticamente.';

  @override
  String get libraryWaitsBusy =>
      'O site está ocupado. Vai continuar automaticamente.';

  @override
  String get libraryOnlyWhileOpen =>
      'Só baixa enquanto o SkyStream está aberto.';

  @override
  String get libraryReasonTooLarge =>
      'Esta unidade não aceita arquivos com mais de 4 GB';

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
  String get libraryPauseAll => 'Pausar tudo';

  @override
  String get libraryResumeAll => 'Retomar tudo';

  @override
  String get libraryDownloadAgain => 'Baixar novamente';

  @override
  String get libraryWaitingNetwork => 'Sem conexão';

  @override
  String get libraryWaitingBusy => 'Site ocupado';

  @override
  String libraryTimeLeft(String time) {
    return 'Restante: $time';
  }

  @override
  String get playerReasonUnsupported =>
      'este tipo de fonte não é reproduzido neste dispositivo';

  @override
  String get homePreviousSlide => 'Título anterior';

  @override
  String get homeNextSlide => 'Próximo título';

  @override
  String get bookmarkAdded => 'Adicionado aos favoritos';

  @override
  String syncedRemoved(String title) {
    return 'Removido do Trakt: $title';
  }

  @override
  String get exploreSource => 'Conteúdo de Explorar';

  @override
  String get exploreSourceMovies => 'Filmes e séries';

  @override
  String get exploreSourceMoviesFrom => 'Filmes e séries do TMDB';

  @override
  String get exploreSourceAnimeFrom => 'Animes do AniList';

  @override
  String exploreSourceNamed(String source) {
    return 'Conteúdo de Explorar: $source';
  }

  @override
  String get exploreFilterOn => 'filtro ativo';

  @override
  String get searchProvidersNone => 'Nenhum provedor encontrado';

  @override
  String get homeRefresh => 'Recarregar';

  @override
  String get exploreHeroFailed => 'Não foi possível carregar estes títulos';

  @override
  String get exploreNothingMatches => 'Nada corresponde a estes filtros';

  @override
  String get exploreNothingHere => 'Nada aqui no momento';

  @override
  String get settingsGroupAccounts => 'Contas e rede';

  @override
  String get settingsLinkElsewhere =>
      'Abra este endereço no celular ou no computador';

  @override
  String get settingsLinkNotOpened => 'Não foi possível abrir este endereço';

  @override
  String libraryEpisodeVoice(String episode, String voice) {
    return '$episode ($voice)';
  }

  @override
  String titleEpisodeNumber(int number) {
    return 'Episódio $number';
  }

  @override
  String get titleEpisodeNoName => 'Episódio';

  @override
  String titleEpisodesInRange(String range) {
    return 'Episódios $range';
  }

  @override
  String titleSpokenRating(String score) {
    return 'Nota $score';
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
      other: 'Restam $count minutos',
      one: 'Resta $count minuto',
    );
    return '$_temp0';
  }

  @override
  String titlePlayerNotInstalled(String player) {
    return '$player não está instalado, então o player integrado foi usado.';
  }

  @override
  String titlePlayerFailed(String player) {
    return '$player não conseguiu abrir, então o player integrado foi usado.';
  }

  @override
  String titlePlayerMayFail(String player) {
    return 'Talvez $player não reproduza esta fonte.';
  }

  @override
  String get sourcesRefresh => 'Recarregar';

  @override
  String get sourcesDetails => 'Detalhes';

  @override
  String get sourcesDetailsHide => 'Ocultar';

  @override
  String sourcesStatusAddons(int count) {
    return 'Status dos complementos · $count';
  }

  @override
  String sourcesStatusScrapers(int count) {
    return 'Scrapers do Nuvio · $count';
  }

  @override
  String sourcesStatusBoth(int count) {
    return 'Complementos e scrapers · $count';
  }

  @override
  String sourcesTriedIds(String ids) {
    return 'IDs testados: $ids';
  }

  @override
  String get sourcesCopy => 'Copiar';

  @override
  String get sourcesCopied => 'Diagnóstico copiado';

  @override
  String get sourcesWhy => 'Por quê?';

  @override
  String get sourcesNoLink => 'Esta fonte não tem um link válido.';

  @override
  String sourcesOpenFailed(String name) {
    return 'Não foi possível abrir $name.';
  }

  @override
  String get seasonSpecials => 'Especiais';

  @override
  String get libraryNoticeRunning => 'Baixando';

  @override
  String get libraryNoticeFinished => 'Baixado';

  @override
  String get libraryNoticeStopped => 'Parou. Abra o SkyStream para continuar.';

  @override
  String playerNameAndState(String name, String state) {
    return '$name: $state';
  }

  @override
  String get watchParty => 'Assistir em grupo';

  @override
  String get partyStart => 'Começar a assistir em grupo';

  @override
  String get partyAbout =>
      'Cada pessoa usa as próprias extensões. O momento do filme, as pausas e o chat são compartilhados.';

  @override
  String get partyCode => 'Código para participar';

  @override
  String get partyShare => 'Compartilhar';

  @override
  String partyInvitation(String title, String code) {
    return 'Assista $title comigo no SkyStream. Abra as Configurações, escolha “Participar com um código” e digite $code.';
  }

  @override
  String get partyHere => 'Quem está aqui';

  @override
  String get partyInvite => 'Convidar';

  @override
  String get partyChat => 'Chat';

  @override
  String partyYou(String name) {
    return '$name (você)';
  }

  @override
  String get partyGuest => 'Participante';

  @override
  String get partyHost => 'Quem organiza';

  @override
  String get partyReady => 'Tudo pronto';

  @override
  String get partyLooking => 'Procurando uma fonte';

  @override
  String get partyNoSource => 'Nenhuma fonte';

  @override
  String get partyAway => 'Ausente';

  @override
  String get partyTogether => 'Começar para todos';

  @override
  String get partyHostStarts => 'Quem organiza inicia o filme.';

  @override
  String get partyComeBack => 'Voltar ao filme';

  @override
  String get partyMissing =>
      'Nenhuma das suas extensões tem este título. Escolha você uma fonte, e ela vai acompanhar o grupo.';

  @override
  String get partyByHand => 'Escolha uma fonte, e ela vai acompanhar o grupo.';

  @override
  String get partyEveryone => 'Todos podem pausar';

  @override
  String get partyLeave => 'Sair do grupo';

  @override
  String get partyName => 'Seu nome';

  @override
  String get partyJoin => 'Participar com um código';

  @override
  String get partyJoinLine => 'Para assistir junto com quem começou um grupo';

  @override
  String get partyJoinNow => 'Participar';

  @override
  String get partyCodeWrong =>
      'Um código tem oito caracteres, entre letras e números.';

  @override
  String get partyConnecting => 'Conectando…';

  @override
  String get partyAgain => 'Reconectando…';

  @override
  String get partyNotThere =>
      'Nenhum grupo tem esse código. Talvez já tenha sido encerrado.';

  @override
  String get partyFull => 'Este grupo está cheio.';

  @override
  String get partyTooMany => 'Muitas tentativas. Tente novamente em uma hora.';

  @override
  String get partyClosed =>
      'Não é possível assistir em grupo no momento. Tente novamente mais tarde.';

  @override
  String get partyOffline =>
      'Não foi possível acessar o grupo. Verifique sua conexão.';

  @override
  String get partyOver => 'O grupo foi encerrado.';

  @override
  String get partyMessage => 'Mensagem';

  @override
  String get partySend => 'Enviar';

  @override
  String get partyNoMessages => 'Nenhuma mensagem ainda';

  @override
  String partyPaused(String name) {
    return 'Pausa para todos: $name';
  }

  @override
  String get partyYouPaused => 'Você pausou para todos';

  @override
  String partyWaitingFor(String name) {
    return 'Esperando $name';
  }

  @override
  String partyWaitingForMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Esperando $count pessoas',
      one: 'Esperando $count pessoa',
    );
    return '$_temp0';
  }

  @override
  String partyPeople(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count pessoas aqui',
      one: '$count pessoa aqui',
    );
    return '$_temp0';
  }

  @override
  String get partyOnlyHostPauses => 'Só quem organiza pode pausar';

  @override
  String get partyOnlyHostJumps => 'Só quem organiza pode voltar ou avançar';

  @override
  String get partyOnlyHostPicks =>
      'Só quem organiza pode escolher o que assistir';

  @override
  String get partyGoesOn => 'Você ainda está no grupo.';

  @override
  String partySwitch(String title) {
    return 'Mudar para $title';
  }

  @override
  String get partyNoSwitch => 'Não é possível escolher outro filme agora.';

  @override
  String playerOptionsSubtitles(String track) {
    return 'Opções, legendas: $track';
  }

  @override
  String get playerSeekBar => 'Barra de progresso';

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
  String get playerNextEpisode => 'Próximo episódio';

  @override
  String playerNextEpisodeIn(int count) {
    return 'A seguir em $count s';
  }

  @override
  String playerNextStartsAfter(int count) {
    return 'Começa automaticamente em $count segundos';
  }

  @override
  String playerNextSkips(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Pula $count episódios filler',
      one: 'Pula $count episódio filler',
    );
    return '$_temp0';
  }

  @override
  String get settingsNotSavedUndone => 'Não foi possível salvar.';

  @override
  String get settingsPlayerLine => 'Gestos, reprodução, qualidade, botões';

  @override
  String get settingsPlayerGestures => 'Gestos na tela';

  @override
  String get settingsPlayerPlayback => 'Reprodução';

  @override
  String get settingsPlayerControls => 'Controles';

  @override
  String get settingsMaximumVolume => 'Volume máximo';

  @override
  String settingsVolumeLouder(int percent) {
    return '$percent% · mais alto que o original';
  }

  @override
  String settingsVolumeNoBoost(int percent) {
    return '$percent% · sem amplificação';
  }

  @override
  String get settingsMaximumVolumeHelp =>
      'Acima de 100%, o player deixa o som mais alto do que foi gravado. Filmes com som baixo ficam mais altos; os que já são altos podem distorcer.';

  @override
  String get settingsQualityFilter => 'Modo do filtro de qualidade';

  @override
  String get settingsQualityFilterAll => 'Mostrar todas (só ordenar)';

  @override
  String get settingsQualityFilterAllLine =>
      'As fontes são ordenadas pela sua preferência de qualidade, mas nenhuma é ocultada.';

  @override
  String get settingsQualityFilterHideBelow =>
      'Ocultar fontes abaixo da preferência';

  @override
  String get settingsQualityFilterHideBelowLine =>
      'Só aparecem fontes com a sua qualidade preferida ou superior. Se não houver nenhuma, todas aparecem.';

  @override
  String get settingsQualityFilterHideAbove =>
      'Ocultar fontes acima da preferência';

  @override
  String get settingsQualityFilterHideAboveLine =>
      'Só aparecem fontes com a sua qualidade preferida ou inferior (economia de dados). Se não houver nenhuma, todas aparecem.';

  @override
  String get settingsQualityFilterNote =>
      'O limite deste filtro é a sua preferência de qualidade (Wi-Fi ou móvel).';

  @override
  String get settingsSubtitlesLine => 'Padrão, tamanho, cor, posição';

  @override
  String get settingsSubtitlesAppearance => 'Aparência';

  @override
  String get settingsSubtitlesPreview => 'Prévia das legendas';

  @override
  String get settingsNetworkLine => 'DNS sobre HTTPS, proxy do GitHub';

  @override
  String get settingsDnsLine =>
      'Consulta os endereços dos sites por uma conexão criptografada, no app inteiro e nas extensões.';

  @override
  String settingsDnsSilent(String service) {
    return '$service · não responde, então o DNS do dispositivo é usado';
  }

  @override
  String get settingsDnsAddressNeeded =>
      'Insira um endereço que comece com https://';

  @override
  String settingsDnsNoAnswer(String host) {
    return '$host não responde.';
  }

  @override
  String settingsDnsNotDns(String host) {
    return '$host responde, mas não como um servidor de DNS sobre HTTPS.';
  }

  @override
  String settingsDnsRefused(String host) {
    return '$host se recusa a responder a este app.';
  }

  @override
  String settingsDnsBlocksAds(String host) {
    return '$host · bloqueia anúncios';
  }

  @override
  String get settingsSaveAnyway => 'Salvar mesmo assim';

  @override
  String get libraryFolder => 'Local dos downloads';

  @override
  String get libraryFolderUsual => 'Pasta Downloads deste dispositivo';

  @override
  String get libraryFolderOther => 'Outra pasta';

  @override
  String get libraryFolderOtherHint =>
      'Em um cartão, uma unidade ou outro lugar';

  @override
  String get libraryFolderNote =>
      'Os vídeos vão para uma pasta chamada Skystream nesse local. O que você já baixou fica onde está.';

  @override
  String get libraryFolderTrying => 'Verificando se o app pode salvar ali…';

  @override
  String get libraryFolderFull => 'Não há mais espaço nessa pasta.';

  @override
  String get libraryFolderNotAllowed =>
      'O app não tem permissão para salvar ali. Você pode mudar isso nas configurações do dispositivo.';

  @override
  String get libraryFolderUnwritable =>
      'O app não consegue salvar nessa pasta. Escolha outra.';

  @override
  String get libraryFolderGone =>
      'Não é possível acessar essa pasta. A unidade ou o cartão ainda está conectado?';

  @override
  String get libraryFolderNoWindow =>
      'Este dispositivo não tem como escolher uma pasta.';

  @override
  String get libraryParallel => 'Downloads simultâneos';

  @override
  String libraryParallelCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count por vez',
      one: 'Um por vez',
    );
    return '$_temp0';
  }

  @override
  String get libraryConnections => 'Conexões por download';

  @override
  String libraryConnectionsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count conexões',
      one: 'Uma conexão',
    );
    return '$_temp0';
  }

  @override
  String get libraryConnectionsNote =>
      'Mais conexões podem ser mais rápidas. Alguns sites só permitem uma.';

  @override
  String get searchMoviesAndShows => 'Filmes e séries';

  @override
  String searchIn(String what) {
    return 'Pesquisar em: $what';
  }

  @override
  String searchStatusProviders(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count provedores',
      one: '$count provedor',
    );
    return '$_temp0';
  }

  @override
  String searchStatusAnswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count responderam',
      one: '$count respondeu',
      zero: '$count responderam',
    );
    return '$_temp0';
  }

  @override
  String searchStatusAllAnswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'todos responderam',
      one: 'respondeu',
    );
    return '$_temp0';
  }

  @override
  String searchStatusFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count falharam',
      one: '$count falhou',
    );
    return '$_temp0';
  }

  @override
  String searchStatusSiteChecks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count verificações de sites',
      one: '$count verificação de site',
    );
    return '$_temp0';
  }

  @override
  String get searchOneSearching => 'Pesquisando…';

  @override
  String get searchOneSiteCheck => 'Aguardando a verificação do site';

  @override
  String searchOneSoFar(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count resultados',
      one: '$count resultado',
    );
    return '$_temp0 até agora';
  }

  @override
  String get gridAddonGone =>
      'Este complemento está desativado ou não está mais instalado';

  @override
  String get gridManageAddons => 'Ir para complementos';

  @override
  String get exploreSourceStremioFrom => 'Catálogos dos seus complementos';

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
      'Nenhum dos seus complementos tem fontes ainda. Para reproduzir algo, instale um que tenha.';

  @override
  String get exploreNoAddons => 'Nenhum complemento ainda';

  @override
  String get exploreNoAddonsHint =>
      'Instale o Cinemeta para ter catálogos e depois um complemento que tenha fontes.';

  @override
  String get exploreNoCatalogs => 'Nenhum catálogo para explorar';

  @override
  String get exploreNoCatalogsHint =>
      'Nenhum dos seus complementos tem catálogo. O Cinemeta tem.';

  @override
  String get exploreCatalogsEmpty => 'Seus catálogos estão vazios no momento';

  @override
  String get exploreSearchNone => 'Nenhum resultado encontrado';

  @override
  String get exploreSearchNoneHint => 'Tente outro título ou confira a grafia.';

  @override
  String homeCheckRunning(String site) {
    return 'Verificando $site automaticamente…';
  }

  @override
  String get playerPlaysFromStartOnly =>
      'Esta fonte não permite avançar nem voltar. Ela só é reproduzida do início.';

  @override
  String get playerMinuteMissing =>
      'Falta um trecho de cerca de um minuto neste vídeo.';

  @override
  String get playerSubtitlesNotLoaded =>
      'Não foi possível carregar estas legendas.';

  @override
  String get playerAudioNotPlayable =>
      'Essa faixa de áudio não pode ser reproduzida.';

  @override
  String get playerReasonUndecodable =>
      'este dispositivo não reproduz este formato de vídeo';

  @override
  String get settingsDefaultPlayerNote =>
      'O outro player já precisa estar instalado. O que você assistir nele não entra no seu histórico.';

  @override
  String get settingsLinkQrCode => 'QR code deste endereço';

  @override
  String get accountSubtitleServices => 'Serviços de legendas';

  @override
  String get accountBuiltIn => 'Acesso integrado';

  @override
  String get accountOwnKey => 'Sua própria chave API';

  @override
  String get accountKeySaved => 'Chave API salva';

  @override
  String get accountNotSet => 'Não configurado';

  @override
  String accountSignedInAs(String name) {
    return 'Conectado como $name';
  }

  @override
  String accountSetUp(String service) {
    return '$service está configurado.';
  }

  @override
  String get accountKeyOptional => 'Chave API (opcional)';

  @override
  String get accountKeyNeeded => 'Insira sua chave API.';

  @override
  String get accountBothOrNeither =>
      'Preencha o nome e a senha, ou nenhum dos dois.';

  @override
  String get accountShowPassword => 'Mostrar senha';

  @override
  String get accountCreate => 'Criar conta';

  @override
  String get accountGetKey => 'Obter chave';

  @override
  String get accountSubDlFetch =>
      'Ou entre com sua conta para obter a chave. Sua senha não fica guardada.';

  @override
  String accountKeyUnknown(String service) {
    return '$service não reconhece esta chave. Copie de novo da sua conta.';
  }

  @override
  String accountSignInRefused(String service) {
    return '$service não aceita este nome ou esta senha.';
  }

  @override
  String accountWithoutKey(String service) {
    return 'Esta conta do $service ainda não tem chave. Crie uma no site do serviço.';
  }

  @override
  String accountNoAnswer(String service) {
    return '$service não responde. Verifique sua conexão.';
  }

  @override
  String accountPause(String service) {
    return '$service pede uma pausa. Tente novamente mais tarde.';
  }

  @override
  String accountPauseMinutes(String service, int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: '$service pede uma pausa. Tente novamente em $minutes minutos.',
      one: '$service pede uma pausa. Tente novamente em um minuto.',
    );
    return '$_temp0';
  }

  @override
  String accountBlocked(String service) {
    return '$service respondeu com uma página da web em vez de dados. Sua rede ou uma verificação contra robôs pode estar bloqueando. Tente outra rede.';
  }

  @override
  String accountBlockedTryDns(String service) {
    return '$service respondeu com uma página da web em vez de dados. Sua rede ou uma verificação contra robôs pode estar bloqueando. Tente outra rede ou ative DNS sobre HTTPS em Configurações › Rede.';
  }

  @override
  String accountUnreadable(String service) {
    return '$service deu uma resposta que o SkyStream não entende.';
  }

  @override
  String get accountUnprotected =>
      'O armazenamento protegido deste computador não aceita as credenciais do SkyStream. Elas ficam no arquivo de configurações do app, onde outros programas podem lê-las.';

  @override
  String get settingsIntegrations => 'Integrações e metadados';

  @override
  String get settingsIntegrationsLine => 'Chave do TMDB, botões de pular';

  @override
  String get settingsMetadata => 'Metadados';

  @override
  String get settingsSkipping => 'Botões de pular';

  @override
  String get settingsAnimeSkip => 'AnimeSkip';

  @override
  String get settingsAnimeSkipLine =>
      'Encontra a abertura e o encerramento de animes · Beta';

  @override
  String get settingsIntroDb => 'IntroDB';

  @override
  String get settingsIntroDbLine => 'Encontra a abertura de séries · Beta';

  @override
  String get accountTmdbKey => 'Chave API do TMDB';

  @override
  String get accountTmdbNuvio => 'Usando a chave do Nuvio';

  @override
  String get accountTmdbMissing =>
      'Não configurada. A página Explorar e os pôsteres precisam de uma.';

  @override
  String get accountTmdbHelp =>
      'Os filmes e as séries de Explorar, os pôsteres e as descrições vêm do TMDB. Ter sua própria chave é grátis.';

  @override
  String get accountTmdbLongToken =>
      'Este é o token de acesso longo do TMDB. Copie a chave API, que é mais curta.';

  @override
  String get accountTmdbEnter => 'Inserir chave';

  @override
  String get accountNuvioTmdbKey => 'Remover a chave do TMDB do Nuvio';

  @override
  String get accountNuvioTmdbKeyLine => 'Salva antes para os plugins do Nuvio';

  @override
  String get accountNuvioTmdbRemove => 'Remover a chave do TMDB do Nuvio?';

  @override
  String get accountNuvioTmdbRemoveBody =>
      'Os plugins do Nuvio passam a usar a mesma chave que o resto do app.';

  @override
  String accountSignInEnded(String service) {
    return 'Sua sessão no $service terminou.';
  }

  @override
  String get accountSignInAgain => 'Entre novamente em Configurações › Contas.';

  @override
  String get accountTrakt => 'Trakt';

  @override
  String get accountSimkl => 'Simkl';

  @override
  String get accountMyAnimeList => 'MyAnimeList';

  @override
  String get accountAniList => 'AniList';

  @override
  String get accountTracking => 'Acompanhamento';

  @override
  String get accountSectionLine => 'Legendas, acompanhamento, Debrid e mais';

  @override
  String get accountConnected => 'Conectado';

  @override
  String get accountNotConnected => 'Não conectado';

  @override
  String get accountEnded => 'Esta sessão terminou. Entre novamente.';

  @override
  String get accountStuck =>
      'O SkyStream não consegue ler as credenciais salvas. Tente novamente ou entre de novo.';

  @override
  String get accountStuckKeyring =>
      'O SkyStream não consegue ler as credenciais salvas. Desbloqueie seu chaveiro ou entre de novo.';

  @override
  String accountConnect(String service) {
    return 'Conectar ao $service';
  }

  @override
  String accountCodeHelpOpen(String service) {
    return 'Abra a página do $service e autorize o SkyStream. O código já vai preenchido.';
  }

  @override
  String get accountCodeHelpScan => 'Ou escaneie o QR code com o celular.';

  @override
  String get accountCodeHelpTv =>
      'Escaneie o QR code com o celular, ou acesse o endereço em qualquer dispositivo e digite o código. Depois, autorize o SkyStream.';

  @override
  String accountCodeOpen(String site) {
    return 'Abrir $site';
  }

  @override
  String get accountCodeCopy => 'Copiar código';

  @override
  String get accountCodeAsking => 'Obtendo um código…';

  @override
  String accountCodeWaiting(String service) {
    return 'Aguardando o $service…';
  }

  @override
  String accountCodeTrying(String service) {
    return '$service não responde. Tentando de novo…';
  }

  @override
  String accountCodeNoBrowser(String address) {
    return 'Nenhum navegador abriu. Acesse $address em qualquer dispositivo e digite o código.';
  }

  @override
  String get accountCodeExpired => 'O código expirou.';

  @override
  String get accountCodeNew => 'Obter novo código';

  @override
  String accountDeclined(String service) {
    return 'Você recusou o acesso no $service.';
  }

  @override
  String accountReadOnly(String service) {
    return '$service só deu permissão de leitura, então nada pôde ser enviado. Autorize o SkyStream também a gravar.';
  }

  @override
  String accountWrongApp(String service) {
    return '$service não aceita esta versão do SkyStream. Uma atualização pode ajudar.';
  }

  @override
  String get accountNotKept =>
      'Este dispositivo não conseguiu guardar as credenciais, então a conta não foi conectada.';

  @override
  String get accountNoOwnBrowser =>
      'O navegador próprio do SkyStream não inicia.';

  @override
  String get accountNoOwnBrowserWindows =>
      'O navegador próprio do SkyStream não inicia. No Windows 10, ele precisa do WebView2 Runtime da Microsoft.';

  @override
  String accountNotConnectedTitle(String service) {
    return 'Não foi possível conectar a conta do $service';
  }

  @override
  String accountIsConnected(String service) {
    return '$service está conectado.';
  }

  @override
  String get accountDisconnect => 'Desconectar';

  @override
  String accountDisconnectAsk(String service) {
    return 'Desconectar do $service?';
  }

  @override
  String accountDisconnectBody(String service) {
    return 'O que você assistiu fica no $service.';
  }

  @override
  String accountDisconnectWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count registros do que você assistiu ainda não foram enviados e serão perdidos.',
      one: 'Um registro do que você assistiu ainda não foi enviado e será perdido.',
    );
    return '$_temp0';
  }

  @override
  String accountEndedTitle(String service) {
    return 'Sua sessão no $service terminou';
  }

  @override
  String accountStuckTitle(String service) {
    return 'O SkyStream não consegue ler suas credenciais do $service';
  }

  @override
  String accountRenewBody(String service) {
    return 'Entre novamente para continuar sincronizando o que você assiste. Se desconectar, o que você assistiu fica no $service.';
  }

  @override
  String accountRenewWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count registros do que você assistiu ainda não foram enviados. Se desconectar, eles serão perdidos.',
      one: 'Um registro do que você assistiu ainda não foi enviado. Se desconectar, ele será perdido.',
    );
    return '$_temp0';
  }

  @override
  String get accountRenew => 'Entrar novamente';

  @override
  String get playerTooHeavy =>
      'Este vídeo é pesado demais para este dispositivo.';

  @override
  String playerTooHeavyLighter(String options, String tab) {
    return 'Este vídeo é pesado demais para este dispositivo. Mais leve: $options › $tab';
  }

  @override
  String get playerReasonNotSafe =>
      'a conexão não é segura, confira a data e a hora do dispositivo';

  @override
  String get playerReasonLinkGone => 'o link não funciona mais';

  @override
  String get playerPanelSourceSoftware => 'Decodificado por software';

  @override
  String get playerPanelSourceChecked => 'Passou pela verificação do site';

  @override
  String get playerPanelAudioUnread =>
      'Não foi possível ler as faixas de áudio';

  @override
  String get playerPanelAudioDelayKept => 'Lembrado para este título';

  @override
  String get playerPanelTrackForced => 'Forçada';

  @override
  String get playerPanelTrackSdh => 'SDH';

  @override
  String get playerPanelTrackCommentary => 'Comentários';

  @override
  String get playerPanelSubtitleFailed =>
      'Falha ao carregar · Tentar novamente';

  @override
  String get playerPanelSubtitleUnread => 'Não foi possível ler as legendas';

  @override
  String get playerPanelSubtitleNoEpisode =>
      'Este episódio não está no arquivo';

  @override
  String get playerPanelSubtitleNoPicker =>
      'Este dispositivo não tem um app para escolher arquivos';

  @override
  String get playerPanelSubtitleSecond => 'Segunda legenda';

  @override
  String get playerSearchAllLanguages => 'Todos os idiomas';

  @override
  String get playerStyleStyled => 'Legendas estilizadas';

  @override
  String get playerStyleAsMade => 'Como no original';

  @override
  String get playerStyleMine => 'Meu estilo';

  @override
  String get playerStatsEngine => 'Motor';

  @override
  String get playerStatsPicture => 'Imagem';

  @override
  String get playerStatsVideo => 'Vídeo';

  @override
  String get playerStatsHardware => 'hardware';

  @override
  String get playerStatsSoftware => 'software';

  @override
  String get playerStatsBuffer => 'Buffer';

  @override
  String get playerStatsDropped => 'Quadros perdidos';

  @override
  String get playerStatsRow => 'Estatísticas de reprodução';

  @override
  String get playerStatsRowLine =>
      'Mostra decodificador, taxa de bits, buffer e quadros perdidos sobre o filme';

  @override
  String get playerSeekPicturesRow => 'Imagens na barra de progresso';

  @override
  String get playerSubtitleLanguageAuto =>
      'O idioma do app, ou inglês se não houver legenda nele';

  @override
  String playerStartupTrying(String source) {
    return 'Tentando $source';
  }

  @override
  String get playerStartupChecking => 'Verificando as fontes…';

  @override
  String get playerStartupHeld => 'Escolha uma fonte';

  @override
  String get playerStartupChooseFile => 'Escolha um arquivo';

  @override
  String playerStartupFiles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count arquivos',
      one: '$count arquivo',
    );
    return '$_temp0';
  }

  @override
  String get playerStartupTryAgain => 'Tentar novamente';

  @override
  String get playerStartupElsewhere => 'Abrir em outro player';

  @override
  String playerStartupElsewhereIn(String player) {
    return 'Abrir em $player';
  }

  @override
  String playerStartupElsewhereLost(String player, String headers) {
    return '$player não consegue enviar $headers, e esta fonte pode precisar disso.';
  }

  @override
  String playerStartupElsewhereOver(String player) {
    return '$player começa do início.';
  }

  @override
  String playerStartupElsewhereMissing(String player) {
    return '$player não está neste dispositivo.';
  }

  @override
  String playerStartupElsewhereFailed(String player) {
    return '$player não abriu o link.';
  }

  @override
  String get nuvioSearchForStreams => 'Procurar fontes';

  @override
  String get stremioSearchAddons => 'Procurar nos complementos';

  @override
  String sourcesDebridSending(String service) {
    return 'Enviando magnet para $service…';
  }

  @override
  String get sourcesDebridReading => 'Lendo o conteúdo do torrent…';

  @override
  String sourcesDebridPreparing(String service) {
    return '$service: preparando…';
  }

  @override
  String sourcesDebridFetching(String service, int percent) {
    return '$service: baixando $percent%';
  }

  @override
  String get sourcesDebridUnlocking => 'Liberando o link direto…';

  @override
  String get titleForgetFailed =>
      'Não foi possível remover este título do histórico';

  @override
  String get titleStillLoading =>
      'Ainda carregando. Este demora mais que o normal.';

  @override
  String get titleOpening => 'Abrindo…';

  @override
  String get titleBookmarked => 'Nos favoritos';

  @override
  String get titleNameCopied => 'Copiado para a área de transferência';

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
    return 'Episódio $number da temporada $season';
  }

  @override
  String get titleNextEpisode => 'Próximo episódio';

  @override
  String titleAirsIn(String episode) {
    return '$episode vai ao ar em';
  }

  @override
  String get titleAiringNow => 'No ar agora';

  @override
  String titleDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days dias',
      one: '$days dia',
    );
    return '$_temp0';
  }

  @override
  String titleHours(int hours) {
    return '$hours h';
  }

  @override
  String get titleSortAscending => 'Ordenar episódios, crescente';

  @override
  String get titleSortDescending => 'Ordenar episódios, decrescente';

  @override
  String titleSpokenRange(int from, int to) {
    return 'Episódios $from a $to';
  }

  @override
  String titleChangeRange(String episodes) {
    return '$episodes, mudar intervalo';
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
  String get titleMarkWatched => 'Marcar como assistido';

  @override
  String get titleMarkUnwatched => 'Marcar como não assistido';

  @override
  String get titleMarkUpTo => 'Marcar este e os anteriores como assistidos';

  @override
  String titleMarkedWatched(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString episódios marcados como assistidos',
      one: '$countString episódio marcado como assistido',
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
      other: '$countString episódios marcados como não assistidos',
      one: '$countString episódio marcado como não assistido',
    );
    return '$_temp0';
  }

  @override
  String titleUndoMarks(String what) {
    return 'Desfazer: $what';
  }

  @override
  String titleUndoIsAbove(String what) {
    return '$what. O botão Desfazer está acima dos episódios.';
  }

  @override
  String get titleMarksUndone => 'Desfeito';

  @override
  String get titleUndoFailed => 'Não foi possível desfazer. Tente novamente.';

  @override
  String titleMarkNoSeason(String season) {
    return 'Não foi possível carregar $season. Nada foi marcado.';
  }

  @override
  String get titleMarksNotSaved => 'Não foi possível salvar. Nada foi marcado.';

  @override
  String titleLoadingSeason(String season) {
    return 'Carregando $season…';
  }

  @override
  String get titleSelectEpisodes => 'Selecionar episódios';

  @override
  String get titleSelectThis => 'Selecionar';

  @override
  String titleSelectedCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString selecionados',
      one: '$countString selecionado',
    );
    return '$_temp0';
  }

  @override
  String get titleSelectAll => 'Selecionar tudo';

  @override
  String titleSelectWhole(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Todos os $countString';
  }

  @override
  String get titleSelectSeasons => 'Todas as temporadas';

  @override
  String get titleStopSelecting => 'Parar de selecionar';

  @override
  String get titleUnwatched => 'Não assistido';

  @override
  String titleSelectNoSeason(String season) {
    return 'Não foi possível carregar $season. Nada mais foi selecionado.';
  }

  @override
  String get titleFiller => 'Filler';

  @override
  String get titleRecap => 'Recapitulação';

  @override
  String get titleSkipFiller => 'Pular episódios filler';

  @override
  String get titleSkipFillerLine => 'Fillers e recapitulações';

  @override
  String get titleCast => 'Elenco';

  @override
  String titleCastVoice(String name) {
    return 'Voz: $name';
  }

  @override
  String get titleTrailers => 'Trailers e extras';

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
      other: '$asked provedores',
      one: '$asked provedor',
    );
    return '$having de $_temp0';
  }

  @override
  String titleSourcesSearched(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Pesquisa feita em $count provedores',
      one: 'Pesquisa feita em $count provedor',
    );
    return '$_temp0';
  }

  @override
  String titleSourcesUnanswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count provedores não responderam',
      one: '$count provedor não respondeu',
    );
    return '$_temp0';
  }

  @override
  String get titleSourcesSearching => 'Pesquisando nos seus provedores';

  @override
  String get titleMoreLikeThis => 'Títulos semelhantes';

  @override
  String get nuvioChooseEpisode => 'Escolher um episódio';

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
    return 'Procurar nos complementos: T$season E$episode';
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
      other: '$count fontes',
      one: '$count fonte',
    );
    String _temp1 = intl.Intl.pluralLogic(
      others,
      locale: localeName,
      other: '$others não podem ser salvas',
      one: '$others não pode ser salva',
    );
    return '$_temp0, $_temp1';
  }

  @override
  String get titleTorrentsStay =>
      'Neste dispositivo, os torrents são reproduzidos no player integrado.';

  @override
  String titleTorrentRefused(String player) {
    return 'O sistema não deixou o SkyStream continuar ativo por trás de $player, então o player integrado foi usado.';
  }

  @override
  String titleTorrentUnclear(String player) {
    return 'Este torrent tem vários vídeos, e $player não consegue perguntar qual, então o player integrado foi usado.';
  }

  @override
  String get sourcesByHand => 'Pesquisar manualmente';

  @override
  String get sourcesByHandHelp =>
      'Digite um título ou um ID do TMDB. Só os scrapers do Nuvio são consultados de novo.';

  @override
  String get sourcesByHandField => 'Título ou ID do TMDB';

  @override
  String get sourcesByHandNeedsKey =>
      'Sem uma chave do TMDB, só funciona um ID, como tmdb:603.';

  @override
  String get sourcesByHandImdbNeedsKey =>
      'Um ID do IMDb precisa de uma chave do TMDB. Um ID do TMDB funciona sem ela.';

  @override
  String get sourcesByHandIsFilm =>
      'Esse endereço é de um filme, e isto é uma série.';

  @override
  String get sourcesByHandIsSeries =>
      'Esse endereço é de uma série, e isto é um filme.';

  @override
  String get sourcesByHandFailed =>
      'Não foi possível consultar o TMDB. Um ID funciona mesmo assim.';

  @override
  String sourcesByHandId(String id) {
    return 'ID do TMDB $id';
  }

  @override
  String get sourcesByHandReset => 'Redefinir';

  @override
  String sourcesSearchingFor(String title) {
    return 'Pesquisando: $title';
  }

  @override
  String get titleFindStreams => 'Ir para as fontes';

  @override
  String get titleDirectLinks => 'Mais fontes';

  @override
  String get titleDirectFromScrapers =>
      'Fontes encontradas pelo ID do TMDB, as melhores primeiro.';

  @override
  String get titleDirectFromAddons =>
      'Dos seus complementos, as melhores primeiro.';

  @override
  String get titleDirectFromBoth =>
      'Dos seus complementos e scrapers, as melhores primeiro.';

  @override
  String get titleStreamsFromAddons => 'Fontes dos seus complementos ativados';

  @override
  String get titleNoAddonHasIt =>
      'Nenhum dos seus complementos tem fontes para este título.';

  @override
  String get titleNoDirectNotLinked =>
      'Este anime não está vinculado ao TMDB, então não é possível encontrar mais fontes.';

  @override
  String get titleNoDirectNeedsKey =>
      'O app não tem uma chave do TMDB, então não é possível encontrar mais fontes.';

  @override
  String get titleNoDirectKeyRefused =>
      'O TMDB recusou a chave, então não é possível encontrar mais fontes.';

  @override
  String get titleNoDirectUnreachable =>
      'O TMDB não responde, então não é possível encontrar mais fontes.';

  @override
  String get titleDetailRelease => 'Lançamento';

  @override
  String get titleDetailAwards => 'Prêmios';

  @override
  String get titleDetailAddon => 'Complemento';

  @override
  String get titleDetailImdbId => 'ID do IMDb';

  @override
  String get titleStatusRumored => 'Rumor';

  @override
  String get titleStatusPlanned => 'Em planejamento';

  @override
  String get titleStatusInProduction => 'Em produção';

  @override
  String get titleStatusPostProduction => 'Pós-produção';

  @override
  String get titleStatusReleased => 'Lançado';

  @override
  String get titleStatusReturning => 'Terá novos episódios';

  @override
  String get titleStatusEnded => 'Encerrada';

  @override
  String get titleStatusPilot => 'Piloto';

  @override
  String get titleStatusNotReleased => 'Ainda não lançado';

  @override
  String get titleStatusOnHiatus => 'Em hiato';

  @override
  String titleCreditDirector(String names) {
    return 'Direção: $names';
  }

  @override
  String titleCreditCreator(String names) {
    return 'Criação: $names';
  }

  @override
  String titleCreditWriter(String names) {
    return 'Roteiro: $names';
  }

  @override
  String titleNamesAndOthers(String names, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$names e mais $count',
    );
    return '$_temp0';
  }

  @override
  String get downloadIsQueued => 'Download na fila';

  @override
  String get downloadIsStarting => 'Iniciando download';

  @override
  String downloadIsRunning(String percent) {
    return 'Baixando $percent';
  }

  @override
  String get downloadIsPaused => 'Download pausado';

  @override
  String get downloadIsWaiting => 'Download aguardando';

  @override
  String downloadPercentSpoken(int percent) {
    final intl.NumberFormat percentNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String percentString = percentNumberFormat.format(percent);

    return '$percentString por cento';
  }

  @override
  String get titleDetailWriter => 'Roteiro';

  @override
  String get titleProduction => 'Produção';

  @override
  String titleTagline(String tagline) {
    return '“$tagline”';
  }

  @override
  String get titleSelectSource => 'Selecionar fonte';

  @override
  String get titleDownloadChecking => 'Verificando…';

  @override
  String get titleDownloadSizeUnknown => 'Tamanho desconhecido';

  @override
  String get titleDownloadToUsual => 'Será salvo na sua pasta Downloads';

  @override
  String titleDownloadToFolder(String folder) {
    return 'Será salvo em $folder';
  }

  @override
  String get titleDownloadToApp =>
      'Será salvo nos arquivos do próprio SkyStream';

  @override
  String get titleDownloadNone => 'Nenhuma destas fontes pode ser salva.';

  @override
  String get titleDownloadBegun => 'Download iniciado';

  @override
  String titleDownloadMore(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Depois, mais $countString episódios, cada um de uma fonte como esta',
      one: 'Depois, mais $countString episódio, de uma fonte como esta',
    );
    return '$_temp0';
  }

  @override
  String titleDownloadFirstOf(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Primeiro de $countString';
  }

  @override
  String titleDownloadsBegun(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Baixando $countString episódios',
      one: 'Baixando $countString episódio',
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

    return 'Só foi possível adicionar $countString de $totalString episódios aos seus downloads.';
  }

  @override
  String get titleDownloadOpenSettings => 'Configurações do sistema';

  @override
  String get titleNoEpisodesNotLinked =>
      'Este anime não está vinculado ao TMDB, então não é possível listar os episódios.';

  @override
  String get titleNoEpisodesNeedsKey =>
      'O app não tem uma chave do TMDB, então não é possível listar os episódios.';

  @override
  String get titleNoEpisodesKeyRefused =>
      'O TMDB recusou a chave, então não é possível listar os episódios.';

  @override
  String get titleNoEpisodesUnreachable =>
      'O TMDB não responde, então não é possível listar os episódios.';

  @override
  String get titleCopyOutOfReach =>
      'Não é possível acessar a cópia baixada. O cartão ou a unidade está conectado?';

  @override
  String get titleSelectEpisode => 'Selecionar episódio';

  @override
  String get playerReasonLinkNotRenewed =>
      'o link expirou e não pôde ser renovado';

  @override
  String get extFilesMissing => 'Os arquivos sumiram';

  @override
  String get extFaultEmpty => 'Insira um endereço ou um código';

  @override
  String get extFaultEmptyAddress => 'Insira um endereço';

  @override
  String get extFaultBadAddress =>
      'Isso não é um endereço da web nem um código';

  @override
  String get extFaultNoAddress => 'Isso não é um endereço da web';

  @override
  String get extFaultUnknownCode =>
      'Nenhum repositório tem esse código. Confira como ele se escreve.';

  @override
  String get extFaultCodeServiceBusy =>
      'O serviço que conhece os códigos está ocupado. Tente novamente em um minuto ou insira o endereço do próprio repositório.';

  @override
  String extFaultWebPage(String what) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'Esse endereço mostra uma página da web. O endereço de um complemento leva a um arquivo, geralmente manifest.json.',
      'other': 'Esse endereço mostra uma página da web. O endereço de um repositório leva a um arquivo, que geralmente termina em .json.',
    });
    return '$_temp0';
  }

  @override
  String extFaultNotARepository(String what) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'Há um arquivo nesse endereço, mas não é um complemento',
      'other': 'Há um arquivo nesse endereço, mas não é um repositório',
    });
    return '$_temp0';
  }

  @override
  String get extFaultBroken =>
      'O arquivo está danificado e não pode ser lido. Só quem o publica pode corrigi-lo.';

  @override
  String get extFaultChangedKind =>
      'Este endereço traz algo diferente de antes. Remova-o e adicione-o de novo.';

  @override
  String get extFollowAgain =>
      'Este endereço agora tem um só repositório, não uma lista. Deixe de segui-lo e adicione-o de novo.';

  @override
  String get extFaultEmptyList => 'Não há nada para instalar na lista';

  @override
  String extFaultTooMany(String count) {
    return 'A lista é maior do que este app consegue ler ($count no máximo)';
  }

  @override
  String extFaultNoHost(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes':
          'Não foi possível encontrar $host. Verifique sua conexão e o endereço.',
      'other': 'Não foi possível encontrar esse endereço. Confira-o e verifique sua conexão.',
    });
    return '$_temp0';
  }

  @override
  String extFaultNoConnection(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes':
          'Não foi possível conectar a $host. Verifique sua conexão ou tente mais tarde.',
      'other': 'Não foi possível conectar. Verifique sua conexão ou tente mais tarde.',
    });
    return '$_temp0';
  }

  @override
  String extFaultTimeout(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host demora demais para responder. Tente novamente mais tarde.',
      'other': 'Demora demais para responder. Tente novamente mais tarde.',
    });
    return '$_temp0';
  }

  @override
  String extFaultInsecure(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes':
          'A conexão com $host não é segura. Confira a data e a hora do dispositivo.',
      'other':
          'A conexão não é segura. Confira a data e a hora do dispositivo.',
    });
    return '$_temp0';
  }

  @override
  String extFaultGithubProxy(String reason) {
    return '$reason Se o GitHub for bloqueado onde você está, ative Proxy do GitHub.';
  }

  @override
  String get extFaultNotFound => 'Não há nada nesse endereço';

  @override
  String extFaultRefused(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host se recusa a responder a este app',
      'other': 'O servidor se recusa a responder a este app',
    });
    return '$_temp0';
  }

  @override
  String extFaultRateLimited(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host pede uma pausa. Tente novamente em alguns minutos.',
      'other': 'O servidor pede uma pausa. Tente novamente em alguns minutos.',
    });
    return '$_temp0';
  }

  @override
  String extFaultServerError(String known, String host, String number) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes':
          '$host está com um problema agora (erro $number). Tente mais tarde.',
      'other':
          'O servidor está com um problema agora (erro $number). Tente mais tarde.',
    });
    return '$_temp0';
  }

  @override
  String extFaultTooLarge(String size) {
    return 'Grande demais para carregar ($size no máximo)';
  }

  @override
  String get extFaultNoRoom =>
      'Seus repositórios são grandes demais juntos. Remova um primeiro.';

  @override
  String get extFaultBadDownload => 'O download está danificado';

  @override
  String get extFaultWrongPlugin =>
      'O download é outra extensão, não a da lista, então não foi instalado';

  @override
  String get extFaultNameClash =>
      'Uma extensão instalada usa o mesmo nome de pasta';

  @override
  String get extFaultReservedName =>
      'O nome é reservado para este app, então não é possível instalar';

  @override
  String get extFaultNoSpace => 'Não há mais espaço neste dispositivo';

  @override
  String get extFaultMemory =>
      'Precisa de mais memória RAM do que este dispositivo pode oferecer';

  @override
  String get extFaultHung =>
      'Parou de responder duas vezes. Haverá outra tentativa quando o app for iniciado de novo.';

  @override
  String get extFaultLoadFailed => 'Não é possível carregar';

  @override
  String extFaultLoadFailedWhy(String words) {
    return 'Não é possível carregar: $words';
  }

  @override
  String get playerPipRowOn =>
      'O vídeo também continua em uma janela pequena quando você sai do app';

  @override
  String get playerPictureInPicture => 'Modo picture-in-picture';

  @override
  String get playerInPictureInPicture => 'Reproduzindo em picture-in-picture';

  @override
  String get playerBringPictureBack => 'Trazer a imagem de volta';

  @override
  String playerSpokenLeft(String time, String length) {
    return 'Restante: $time de $length';
  }

  @override
  String get playerShowTimeLeft => 'Mostrar o tempo restante';

  @override
  String get playerShowTimePlayed => 'Mostrar o tempo decorrido';

  @override
  String get playerAutoplayNextTitle => 'Reproduzir o próximo episódio';

  @override
  String get playerAutoplayNextOn =>
      'O próximo episódio começa automaticamente quando um termina';

  @override
  String get playerAutoplayNextOff =>
      'O próximo episódio é oferecido, mas não começa automaticamente';

  @override
  String get settingsSkipFillerLine =>
      'Pula os fillers e as recapitulações dos animes';

  @override
  String get playerBufferLength => 'Duração do buffer';

  @override
  String playerBufferLengthUpTo(int minutes) {
    return 'Até $minutes min';
  }

  @override
  String get playerBufferLengthNote =>
      'Um buffer maior aguenta melhor uma conexão que vai e volta. O limite é a memória RAM: quanto melhor a imagem, menos minutos cabem.';

  @override
  String playerBufferLengthUpToHls(int minutes) {
    return 'Até $minutes min; vídeos HLS, até 2 min';
  }

  @override
  String get playerDecoder => 'Decodificador';

  @override
  String get playerDecoderAutoLine => 'O que for melhor para este dispositivo';

  @override
  String get playerDecoderDeviceFirst => 'Primeiro o dispositivo';

  @override
  String get playerDecoderDeviceFirstLine =>
      'O app decodifica o que o dispositivo não consegue';

  @override
  String get playerDecoderAppFirst => 'Primeiro o app';

  @override
  String get playerDecoderAppFirstLine =>
      'Tente quando a imagem estiver com defeito. Gasta mais energia';

  @override
  String get playerDecoderDeviceOnly => 'Só o dispositivo';

  @override
  String get playerDecoderDeviceOnlyLine =>
      'O que o dispositivo não decodifica não é reproduzido';

  @override
  String get playerDecoderAppSound => 'Imagem pelo dispositivo, som pelo app';

  @override
  String get playerDecoderAppSoundLine => 'Tente quando o som faltar ou falhar';

  @override
  String get playerDecoderDeviceSound =>
      'Imagem pelo dispositivo, som primeiro pelo dispositivo';

  @override
  String get playerDecoderDeviceSoundLine =>
      'O app decodifica só o som que o dispositivo não consegue';

  @override
  String get playerDecoderSwitchOn =>
      'A placa de vídeo decodifica os vídeos, o que economiza energia';

  @override
  String get playerDecoderSwitchOff =>
      'O processador decodifica os vídeos. Pode ajudar quando a imagem está com defeito';

  @override
  String get playerNightMode => 'Modo noturno';

  @override
  String get playerNightModeLine =>
      'Aumenta as vozes baixas e abaixa o som das cenas barulhentas';

  @override
  String get playerNightModeNotHls =>
      'Aumenta as vozes baixas e abaixa o som das cenas barulhentas, mas não em vídeos HLS';

  @override
  String get playerPassthrough => 'Passagem direta de áudio';

  @override
  String get playerPassthroughAutoLine =>
      'A TV ou o receiver recebe o som original, como Dolby, quando consegue reproduzi-lo';

  @override
  String get playerPassthroughOffLine =>
      'Este dispositivo decodifica o som. Tente quando não ouvir nada';

  @override
  String get playerPassthroughNightMode =>
      'Não é usada com o modo noturno ativado';

  @override
  String get playerPassthroughAppSound =>
      'Não é usada enquanto o app decodifica o som';

  @override
  String get playerAdvanced => 'Avançado';

  @override
  String get playerToneMapping => 'Mapeamento de tons';

  @override
  String get playerToneMappingNote =>
      'Como um vídeo HDR aparece em uma tela sem HDR. Tente outro quando os filmes ficarem escuros ou pálidos demais.';

  @override
  String get playerDeinterlace => 'Desentrelaçamento';

  @override
  String get playerDeinterlaceNote =>
      'Tira as linhas finas que gravações de TV mostram quando algo se move.';

  @override
  String get playerBackgroundAudio => 'Continuar em segundo plano';

  @override
  String get playerBackgroundAudioLine =>
      'Você ouve o vídeo ao abrir outro app ou desligar a tela';

  @override
  String get settingsCrashNotice => 'O SkyStream fechou inesperadamente.';

  @override
  String settingsCrashNoticeWay(String settings, String section, String page) {
    return 'Relatório em $settings › $section › $page.';
  }

  @override
  String get settingsCrashNoticeShare => 'Compartilhar relatório';

  @override
  String get settingsCrashNoticeSave => 'Salvar relatório…';

  @override
  String get settingsResetAlso =>
      'Os downloads e suas credenciais dos serviços de acompanhamento e debrid ficam. As contas de legendas e suas próprias chaves API são removidas do app.';

  @override
  String get settingsResetConfirm => 'Redefinir';

  @override
  String get settingsResetClearing => 'Limpando…';

  @override
  String get settingsResetDone =>
      'As configurações, os favoritos e o histórico foram limpos.';

  @override
  String get settingsResetRefused =>
      'Não foi possível redefinir. Nada foi alterado.';

  @override
  String get settingsResetNeedsRoom => 'Talvez seja preciso liberar espaço.';

  @override
  String get settingsResetPartly => 'Não foi possível limpar tudo.';

  @override
  String get settingsResetAgain =>
      'Reinicie o SkyStream e tente novamente. Talvez seja preciso liberar espaço.';

  @override
  String get settingsFactoryStays =>
      'Os downloads concluídos ficam neste dispositivo, mas o SkyStream não os lista mais. O SkyStream fecha quando terminar. Abra-o novamente para começar do zero.';

  @override
  String get settingsFactorySure => 'Entendo que isso não pode ser desfeito';

  @override
  String get settingsFactoryStopped =>
      'A redefinição parou. Os downloads não concluídos podem ter sido perdidos; todo o resto está como antes. Libere espaço e tente novamente.';

  @override
  String get settingsFactoryDownloads =>
      'Não foi possível excluir os downloads não concluídos.';

  @override
  String get settingsFactoryDownloadsOff =>
      'Os downloads voltam a funcionar quando você reiniciar o SkyStream.';

  @override
  String get settingsFactorySignIns =>
      'Não foi possível excluir suas credenciais: o cofre de senhas do sistema está bloqueado ou não responde.';

  @override
  String get settingsFactoryRest => 'Excluir o resto';

  @override
  String get settingsFactoryRefused =>
      'O Android não deixou o SkyStream excluir os próprios dados. Faça isso na página do app nas configurações do Android: Armazenamento, depois Limpar dados.';

  @override
  String get settingsFactoryOpenSettings => 'Configurações do Android';

  @override
  String get settingsFactoryDone =>
      'Pronto. Abra o SkyStream novamente para começar do zero.';

  @override
  String get settingsFactoryUnfinished =>
      'O SkyStream ainda não conseguiu excluir tudo. Outro app pode estar com um arquivo aberto.';

  @override
  String get settingsResetOnly => 'Redefinir configurações';

  @override
  String get settingsResetOnlyLine =>
      'Suas configurações voltam ao padrão, e as credenciais salvas com elas são removidas. Todo o resto fica.';

  @override
  String get settingsSearch => 'Pesquisar nas configurações';

  @override
  String get settingsLogs => 'Registros';

  @override
  String get settingsLogsNote =>
      'O que o app fez recentemente, do mais novo ao mais antigo. O relatório também traz isso, com as falhas recentes e qual é o dispositivo. Pode conter títulos, sites e nomes de pastas; senhas e chaves são retiradas.';

  @override
  String get settingsLogsEmpty => 'Nada foi registrado ainda.';

  @override
  String get settingsReportSaveAs => 'Salvar…';

  @override
  String get settingsReportSave => 'Salvar relatório';

  @override
  String get settingsReportSaveLine =>
      'Como arquivo de texto em Download/Skystream';

  @override
  String settingsReportSaved(String file) {
    return 'Salvo como $file';
  }

  @override
  String get settingsReportFailed => 'Não foi possível gravar o relatório.';

  @override
  String get settingsReportNotAllowed =>
      'O SkyStream não pode gravar arquivos aqui. Permita isso nas configurações do dispositivo.';

  @override
  String settingsLicenceCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count licenças',
      one: '$count licença',
    );
    return '$_temp0';
  }

  @override
  String get settingsPoweredByFlutter => 'Feito com Flutter';

  @override
  String get settingsLicencesUnread => 'Não foi possível ler as licenças.';

  @override
  String get settingsStorage => 'Armazenamento e redefinição';

  @override
  String get settingsCacheNotCleared =>
      'Não foi possível limpar uma parte do cache.';

  @override
  String updateYouHave(String version) {
    return 'Você tem a versão $version';
  }

  @override
  String get updateWhatsNew => 'Novidades';

  @override
  String get updateHide => 'Ocultar';

  @override
  String get updateHideLine => 'Voltar oculta isto. O download continua.';

  @override
  String updateReady(String version) {
    return 'SkyStream $version está pronto para instalar.';
  }

  @override
  String updateReadyWay(String settings, String about) {
    return 'Instale através de $settings › $about.';
  }

  @override
  String get updateNotAllowed =>
      'O SkyStream ainda não tem permissão para instalar apps. Permita e tente novamente.';

  @override
  String get updateNotOpened => 'O instalador não abriu. Tente novamente.';

  @override
  String get updateGone => 'O arquivo baixado sumiu. Baixe-o novamente.';

  @override
  String get updateStopped => 'O download parou. Tente novamente.';

  @override
  String get updateNoNetwork =>
      'Não foi possível baixar a atualização: sem rede.';

  @override
  String get updateDamaged => 'O arquivo chegou danificado. Tente novamente.';

  @override
  String updateNoRoom(String size) {
    return 'Não há espaço suficiente: a atualização precisa de $size.';
  }

  @override
  String get updateNoFile =>
      'Esta versão não tem um arquivo para o seu dispositivo.';

  @override
  String get updateOpenPage => 'Abrir a página';

  @override
  String updateUpToDate(String when) {
    return 'Atualizado · verificado: $when';
  }

  @override
  String updateIsAvailable(String version) {
    return 'SkyStream $version está disponível';
  }

  @override
  String updateComing(String percent) {
    return 'Baixando · $percent';
  }

  @override
  String get updateReadyLine => 'Pronta para instalar';

  @override
  String get updateChecking => 'Verificando…';

  @override
  String get updateNeverChecked => 'Ainda não verificado';

  @override
  String get updateCheckNoNetwork => 'Falha ao verificar: sem rede';

  @override
  String get updateCheckNoAnswer =>
      'Falha ao verificar: o GitHub não respondeu';

  @override
  String get updateCheckTooMany =>
      'Falha ao verificar: solicitações demais. Tente novamente mais tarde.';

  @override
  String get updateCheckUnread =>
      'Falha ao verificar: não foi possível ler a resposta do GitHub';

  @override
  String get providersAllOff => 'Seus provedores estão desativados';

  @override
  String get providersAllOffBody => 'Ative um em Extensões.';

  @override
  String get playerKeepRunningChannel => 'Torrents em outro player';

  @override
  String get playerKeepRunningTitle => 'O SkyStream continua ativo';

  @override
  String get playerKeepRunningText =>
      'O vídeo do outro player vem daqui. Parar encerra lá também.';

  @override
  String get playerKeepRunningStop => 'Parar';

  @override
  String extFaultOtherSystem(String what, String system, String page) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'Este é um complemento do $system. Adicione-o em $page.',
      'other': 'Este é um repositório do $system. Adicione-o em $page.',
    });
    return '$_temp0';
  }

  @override
  String get extHubChecking => 'Verificando…';

  @override
  String extHubCheckingOf(int done, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: 'Verificando $done de $total repositórios…',
      one: 'Verificando $total repositório…',
    );
    return '$_temp0';
  }

  @override
  String extHubUpdating(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Atualizando $count provedores…',
      one: 'Atualizando $count provedor…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOffline => 'Off-line · instalados funcionam';

  @override
  String extHubAttention(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count requerem atenção',
      one: '$count requer atenção',
    );
    return '$_temp0';
  }

  @override
  String extHubNotCheckedOne(String name) {
    return 'Falha ao verificar $name';
  }

  @override
  String extHubNotCheckedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Falha ao verificar $count repositórios',
      one: 'Falha ao verificar $count repositório',
    );
    return '$_temp0';
  }

  @override
  String extHubUpdated(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count atualizações feitas',
      one: '$count atualização feita',
    );
    return '$_temp0';
  }

  @override
  String get extHubUpToDate => 'Tudo atualizado';

  @override
  String get extHubAutomatic => 'Atualização automática';

  @override
  String get extNotChecked => 'Ainda não verificado';

  @override
  String extChecked(String when) {
    return 'verificado $when';
  }

  @override
  String get extAgoNow => 'agora mesmo';

  @override
  String extAgoMinutes(int count) {
    return 'há $count min';
  }

  @override
  String extAgoHours(int count) {
    return 'há $count h';
  }

  @override
  String extAgoDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'há $count dias',
      one: 'há $count dia',
    );
    return '$_temp0';
  }

  @override
  String get extRowInstalling => 'Instalando…';

  @override
  String extRowUpdatingTo(String version) {
    return 'Atualizando para $version…';
  }

  @override
  String get extRowUpdating => 'Atualizando…';

  @override
  String get extRowRemoving => 'Removendo…';

  @override
  String get extRowLoading => 'Carregando…';

  @override
  String get extRowInstallFailed => 'Falha ao instalar';

  @override
  String extRowUpdateFailedTo(String version) {
    return 'Falha ao atualizar para $version';
  }

  @override
  String get extRowUpdateFailed => 'Falha ao atualizar';

  @override
  String get extRowRemoveFailed => 'Falha ao remover';

  @override
  String extRowUpdatedTo(String version) {
    return 'Atualizado para $version';
  }

  @override
  String get extRowUpdated => 'Atualizado';

  @override
  String get extRowRemoved => 'Removido';

  @override
  String extRowNewer(String version) {
    return 'A versão $version está disponível';
  }

  @override
  String extCheckRunning(String host) {
    return 'Verificando $host…';
  }

  @override
  String extCheckUnreachable(String host) {
    return 'Não foi possível acessar $host';
  }

  @override
  String extCheckBlocked(String host) {
    return '$host bloqueia este app';
  }

  @override
  String extCheckElsewhere(String host) {
    return '$host leva a outro site';
  }

  @override
  String extCheckNotCleared(String host) {
    return '$host ainda pede a verificação';
  }

  @override
  String get extCheckOutdated =>
      'Precisa de um Android System WebView mais novo';

  @override
  String extCheckRefused(String host) {
    return '$host ainda recusa este app';
  }

  @override
  String extCheckKeepsAsking(String host) {
    return '$host pede a verificação toda hora';
  }

  @override
  String get extInstallCopy => 'Instalar esta cópia';

  @override
  String extInstallNamed(String name) {
    return 'Instalar $name';
  }

  @override
  String extInstallCopyNamed(String name) {
    return 'Instalar esta cópia de $name';
  }

  @override
  String get extNotInAnyRepository => 'Em nenhum repositório';

  @override
  String get extBadgeDown => 'Fora do ar';

  @override
  String get extBadgeSlow => 'Lento';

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
      other: '$countString provedores',
      one: '$countString provedor',
    );
    return '$_temp0';
  }

  @override
  String extCountInstalled(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString no app';
  }

  @override
  String extCountNew(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString novidades',
      one: '$countString novidade',
    );
    return '$_temp0';
  }

  @override
  String get extRepoEmpty => 'Lista vazia';

  @override
  String get extRepoFailed => 'Falha ao carregar';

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
      other: 'Seguindo $countString repositórios',
      one: 'Seguindo $countString repositório',
    );
    return '$_temp0';
  }

  @override
  String get extSectionListed => 'Nos repositórios';

  @override
  String extSearchHint(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Pesquisar em $countString provedores',
      one: 'Pesquisar em $countString provedor',
      zero: 'Pesquisar provedores',
    );
    return '$_temp0';
  }

  @override
  String extNoMatch(String query) {
    return 'Nenhum provedor corresponde a “$query”';
  }

  @override
  String get extNothingInstalled =>
      'Nada instalado ainda. Abra um repositório abaixo para instalar provedores.';

  @override
  String get extFirstRunTitle => 'Adicione um repositório para ter provedores';

  @override
  String get extFirstRunBody =>
      'Os repositórios listam os provedores que você pode instalar. Cole um endereço ou digite um código.';

  @override
  String get extAddRepository => 'Adicionar repositório';

  @override
  String get refreshRepository => 'Recarregar';

  @override
  String extensionSystemOff(String system) {
    return '$system está desativado';
  }

  @override
  String extFormSubtitle(String version) {
    return 'Configurações · versão $version';
  }

  @override
  String get extFormProviders => 'Provedores';

  @override
  String get extFormNoneOn => 'Nenhum dos provedores está ativado';

  @override
  String get extFormAddress => 'Endereço do site';

  @override
  String get extFormAddressOwn => 'O da própria extensão';

  @override
  String get extFormAddressOther => 'Outro endereço…';

  @override
  String get extFormNothing => 'Não há nada para configurar aqui.';

  @override
  String get extFormSwitchOn =>
      'Ative a extensão para ver todas as configurações.';

  @override
  String get extFormNotRunning => 'A extensão não está em execução no momento';

  @override
  String get extFormReading => 'Lendo as configurações…';

  @override
  String extFormMissing(String reason) {
    return 'Algumas configurações podem estar faltando: $reason';
  }

  @override
  String get extFormDiscardTitle => 'Descartar as alterações?';

  @override
  String get extFormDiscard => 'Descartar';

  @override
  String get extFormKeepEditing => 'Continuar editando';

  @override
  String get extFormNotSaved =>
      'Não foi possível salvar. O que você mudou continua aqui. Tente novamente.';

  @override
  String get extFormNoRoom =>
      'Não foi possível salvar: não há mais espaço neste dispositivo. O que você mudou continua aqui. Libere espaço e salve de novo.';

  @override
  String get extFormSaved => 'Configurações salvas';

  @override
  String extFormProvidersOff(int off, int all) {
    String _temp0 = intl.Intl.pluralLogic(
      off,
      locale: localeName,
      other: '$off de $all provedores estão desativados',
      one: '$off de $all provedores está desativado',
    );
    return '$_temp0';
  }

  @override
  String extSwapUnknown(String version, String repoName) {
    return 'A versão $version de $repoName será instalada no lugar da cópia que você tem e, a partir daí, as atualizações virão só de $repoName.';
  }

  @override
  String extSwapKeeps(String repoName) {
    return 'O que você configurou nesta extensão, inclusive senhas, fica com a cópia que você tem agora e retorna se você voltar para ela. A nova cópia começa do zero. Só instale se você confia em $repoName.';
  }

  @override
  String playerGoOnFrom(String time) {
    return 'Continuar em $time';
  }

  @override
  String playerGoOnFromOtherDevice(String time) {
    return 'Continuar em $time, onde você parou em outro dispositivo';
  }

  @override
  String extInstallFrom(String name) {
    return 'Instalar de $name';
  }

  @override
  String get extDetailUpdatesFrom => 'Atualizações de';

  @override
  String get extDetailAlsoIn => 'Também em';

  @override
  String extDetailVersionNewer(String version, String newer) {
    return '$version ($newer disponível)';
  }

  @override
  String get extDetailAuthors => 'Autores';

  @override
  String get extDetailLanguages => 'Idiomas';

  @override
  String get extDetailTypes => 'Tipos';

  @override
  String get extDetailSize => 'Tamanho';

  @override
  String get extDetailPackage => 'ID do pacote';

  @override
  String get extDetailUnlisted =>
      'Continua funcionando, mas não recebe mais atualizações';

  @override
  String extDetailUndo(String name) {
    return 'Para desfazer, instale novamente de $name';
  }

  @override
  String extRemoveBody(String name) {
    return 'Os favoritos de $name ficam. O que você configurou nesta extensão, inclusive senhas, fica neste dispositivo até que você o exclua.';
  }

  @override
  String get extForget => 'Excluir as configurações';

  @override
  String extForgetTitle(String name) {
    return 'Excluir as configurações de $name?';
  }

  @override
  String get extForgetBody =>
      'Tudo o que esta extensão guardou neste dispositivo é excluído, inclusive senhas. Se você a instalar de novo, ela começa do zero.';

  @override
  String extForgotten(String name) {
    return 'Configurações de $name excluídas';
  }

  @override
  String extToastInstalled(String name) {
    return 'Instalado: $name';
  }

  @override
  String extToastUpdated(String name) {
    return 'Atualizado: $name';
  }

  @override
  String extToastInstallFailed(String name) {
    return 'Não foi possível instalar $name';
  }

  @override
  String extToastUpdateFailed(String name) {
    return 'Não foi possível atualizar $name';
  }

  @override
  String extToastRemoveFailed(String name) {
    return 'Não foi possível remover $name';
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
          'Isso remove o repositório e os $countString provedores instalados a partir dele.',
      one:
          'Isso remove o repositório e $countString provedor instalado a partir dele.',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveRepoOnly => 'Isso remove o repositório.';

  @override
  String get extRemoveRepoNothing => 'Nada foi instalado a partir dele.';

  @override
  String extRemoveRepoMoves(int count, String name) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$countString provedores ficam e recebem as atualizações de $name.',
      one: '$countString provedor fica e recebe as atualizações de $name.',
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
          '$countString provedores ficam, mas não recebem mais atualizações.',
      one: '$countString provedor fica, mas não recebe mais atualizações.',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveRepoSettings =>
      'As configurações do que for removido, inclusive senhas, ficam neste dispositivo.';

  @override
  String extRemoveRepoUnfollows(String name) {
    return 'A coleção $name deixa de ser seguida.';
  }

  @override
  String get extRemoveRepoChanged => 'Algo mudou enquanto isso.';

  @override
  String extSwapRemoved(String version, String repoName) {
    return 'A versão $version de $repoName será instalada e, a partir daí, as atualizações virão só de $repoName.';
  }

  @override
  String extSwapLeft(String repoName) {
    return 'O que a cópia removida deixou neste dispositivo, inclusive senhas, continua sendo só dela, e a nova cópia não pode ler. Só instale se você confia em $repoName.';
  }

  @override
  String get debrid => 'Debrid';

  @override
  String get debridAbout =>
      'Reproduz torrents pelo seu serviço debrid, como links diretos.';

  @override
  String get debridNotPremium => 'Não é uma conta premium';

  @override
  String debridCodeRefused(String service) {
    return '$service não aceita mais o código';
  }

  @override
  String get debridCodeUnread => 'O código salvo não pode ser lido agora';

  @override
  String get debridStoreUnread =>
      'O armazenamento protegido não pode ser lido agora';

  @override
  String get debridService => 'Serviço';

  @override
  String get debridCode => 'Código';

  @override
  String get debridShowCode => 'Mostrar código';

  @override
  String debridCodeFrom(String page) {
    return 'Copie de $page.';
  }

  @override
  String debridCodeNeeded(String service) {
    return 'Insira seu código do $service.';
  }

  @override
  String debridCodeNeededUnread(String service) {
    return 'Insira seu código do $service. Se já houver um salvo, ele não pode ser lido agora.';
  }

  @override
  String get debridCodeSaved => 'Há um código salvo.';

  @override
  String get debridReplace => 'Substituir';

  @override
  String debridCodeWrong(String service) {
    return '$service diz que este código está errado. Copie-o de novo da página da sua conta.';
  }

  @override
  String debridNoAnswer(String service) {
    return '$service não respondeu a tempo.';
  }

  @override
  String get debridOffline => 'Parece que você está off-line.';

  @override
  String debridTrouble(String service) {
    return '$service está com problemas agora.';
  }

  @override
  String debridTooMany(String service) {
    return '$service recebeu solicitações demais. Aguarde um minuto.';
  }

  @override
  String debridBlocked(String service) {
    return '$service recusa esta rede. O motivo pode ser uma VPN ou seu provedor de internet.';
  }

  @override
  String debridLocked(String service) {
    return '$service bloqueou esta conta.';
  }

  @override
  String debridSays(String service, String message) {
    return '$service diz: $message';
  }

  @override
  String debridAnswerUnread(String service) {
    return '$service deu uma resposta que o SkyStream não consegue ler. Tente novamente mais tarde.';
  }

  @override
  String get debridNotSaved =>
      'Não foi possível salvar o código. O disco está cheio?';

  @override
  String get debridNotDeleted =>
      'Não foi possível excluir o código. O disco está cheio?';

  @override
  String get debridCodeUnreadNote =>
      'O código salvo não pode ser lido agora. Enquanto isso, o debrid fica desativado.';

  @override
  String get debridStoreUnreadNote =>
      'O armazenamento protegido não pode ser lido agora. Enquanto isso, um código salvo nele não funciona.';

  @override
  String get debridDisconnectBody =>
      'O código salvo será excluído. Para conectar de novo, você precisará inseri-lo novamente.';

  @override
  String get libraryReasonDebridSignIn => 'Entre no seu serviço debrid';

  @override
  String get libraryReasonDebridAccount =>
      'Sua conta debrid não aceita mais nada agora';

  @override
  String get libraryReasonDebridFetch =>
      'Seu serviço debrid não conseguiu obter o arquivo';

  @override
  String get libraryDebridFetches =>
      'Seu serviço debrid está obtendo o arquivo';

  @override
  String get libraryNoticeOpen => 'Abra o SkyStream para continuar.';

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
      other: '$count downloads concluídos',
      one: '$count download concluído',
    );
    return '$_temp0';
  }

  @override
  String libraryNoticeStoppedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count downloads parados',
      one: '$count download parado',
    );
    return '$_temp0';
  }

  @override
  String get libraryNoticeNoMemory =>
      'Aguardando este dispositivo ter mais memória RAM livre';

  @override
  String extInstallAll(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Instalar tudo ($countString)';
  }

  @override
  String get extAllInstalled => 'Tudo instalado';

  @override
  String get extStop => 'Parar';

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

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString falharam',
      one: '$countString falhou',
    );
    return '$_temp0';
  }

  @override
  String get extInstallStopped => 'Interrompido';

  @override
  String extCountElsewhere(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString vêm de outro repositório',
      one: '$countString vem de outro repositório',
    );
    return '$_temp0';
  }

  @override
  String extInstalledFrom(String name) {
    return 'Veio de $name';
  }

  @override
  String get extStopFollowing => 'Deixar de seguir';

  @override
  String extStopFollowingAsk(String name) {
    return 'Deixar de seguir $name?';
  }

  @override
  String get extStopFollowingBody =>
      'Os repositórios da coleção ficam, com as extensões deles. Os novos que entrarem nela não serão mais adicionados.';

  @override
  String get extCollectionBrought => 'Trouxe estes repositórios';

  @override
  String extCollectionMissing(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'A coleção lista mais $count que não estão aqui.',
      one: 'A coleção lista mais $count que não está aqui.',
    );
    return '$_temp0';
  }

  @override
  String get extCollectionBroughtNone =>
      'Nenhum dos repositórios da coleção está aqui.';

  @override
  String get extAddHelp => 'Cole um endereço ou digite um código.';

  @override
  String get extAddField => 'Endereço ou código do repositório';

  @override
  String get extAddPaste => 'Colar';

  @override
  String get extAddNothingToPaste => 'Não há texto para colar';

  @override
  String get extAddAdd => 'Adicionar';

  @override
  String get extAddAdding => 'Adicionando…';

  @override
  String extAddReading(int done, int total) {
    return '$done de $total repositórios…';
  }

  @override
  String extAddOpenPage(String page) {
    return 'Abrir $page';
  }

  @override
  String extAddAdded(String name, String what) {
    return '$name adicionado · $what';
  }

  @override
  String extAddAddedNamed(String name) {
    return '$name adicionado';
  }

  @override
  String extAddFollowed(int count, String name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count repositórios de $name adicionados',
      one: '$count repositório de $name adicionado',
    );
    return '$_temp0';
  }

  @override
  String extAddFollowedSome(int count, int total, String name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count de $total repositórios de $name adicionados',
      one: '$count de $total repositórios de $name adicionado',
    );
    return '$_temp0';
  }

  @override
  String extAddAlready(String name) {
    return 'Já foi adicionado · $name';
  }

  @override
  String get extSettingsNeedsAttention => 'Configurações, requer atenção';

  @override
  String extNewsUpdatedOne(String name) {
    return 'Atualizado: $name';
  }

  @override
  String extNewsUpdatedTwo(String first, String second) {
    return 'Atualizados: $first e $second';
  }

  @override
  String extNewsUpdated(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count provedores atualizados',
      one: '$count provedor atualizado',
    );
    return '$_temp0';
  }

  @override
  String extNewsFreshOne(String name) {
    return 'Novo provedor: $name';
  }

  @override
  String extNewsFreshTwo(String first, String second) {
    return 'Novos provedores: $first e $second';
  }

  @override
  String extNewsFresh(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count novos provedores',
      one: '$count novo provedor',
    );
    return '$_temp0';
  }

  @override
  String extNewsUpdatedExtensions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count extensões atualizadas',
      one: '$count extensão atualizada',
    );
    return '$_temp0';
  }

  @override
  String extNewsFreshOneExtension(String name) {
    return 'Nova extensão: $name';
  }

  @override
  String extNewsFreshTwoExtensions(String first, String second) {
    return 'Novas extensões: $first e $second';
  }

  @override
  String extNewsFreshExtensions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count novas extensões',
      one: '$count nova extensão',
    );
    return '$_temp0';
  }

  @override
  String extSwapMayKeep(String repoName) {
    return 'Não se sabe de qual repositório são as configurações desta extensão, então a nova cópia pode lê-las, inclusive senhas. Só instale se você confia em $repoName.';
  }

  @override
  String extSwapGets(String repoName) {
    return 'O que você configurou nesta extensão, inclusive senhas, era para a cópia de $repoName, então a nova cópia recebe isso. Só instale se você confia em $repoName.';
  }

  @override
  String extSwapKeepsFor(String source, String repoName) {
    return 'O que você configurou nesta extensão, inclusive senhas, fica guardado para a cópia de $source. A nova cópia não pode ler isso. Só instale se você confia em $repoName.';
  }

  @override
  String extSwapGoesBack(String repoName) {
    return 'O que você configurou nesta extensão, inclusive senhas, fica com a cópia que você tem agora. A nova cópia recebe de volta o que você tinha configurado quando ela era de $repoName. Só instale se você confia em $repoName.';
  }

  @override
  String extKeptFrom(String source) {
    return 'As configurações de $source foram guardadas. Esta cópia não pode lê-las.';
  }

  @override
  String get extKeptOld =>
      'Há configurações anteriores guardadas, mas não se sabe de qual repositório são. Esta cópia não pode lê-las.';

  @override
  String get extKeptUse => 'Usar aqui';

  @override
  String extKeptUseFrom(String source) {
    return 'Usar configurações de $source';
  }

  @override
  String get extKeptUseOld => 'Usar configurações anteriores';

  @override
  String extKeptTitle(String name) {
    return 'Usar estas configurações de $name aqui?';
  }

  @override
  String extKeptBody(String name, String source, String repoName) {
    return 'Se você as usar, esta cópia de $name poderá ler o que você configurou para $source, inclusive senhas, e o que você configurou nesta cópia será excluído. Só faça isso se você confia em $repoName.';
  }

  @override
  String extKeptBodyOld(String name, String repoName) {
    return 'Não se sabe de qual repositório são estas configurações. Se você as usar, esta cópia de $name poderá lê-las, inclusive senhas, e o que você configurou nesta cópia será excluído. Só faça isso se você confia em $repoName.';
  }

  @override
  String extKeptUsed(String name) {
    return '$name agora usa essas configurações';
  }

  @override
  String get titleChannelDetails => 'Detalhes do canal';

  @override
  String playerQualityLowered(String quality, String better) {
    return 'Agora em $quality. $better é pesado demais para este dispositivo.';
  }

  @override
  String get titleDownloadByDebrid => 'Seu serviço debrid vai obter o arquivo';

  @override
  String get titleDownloadAllByDebrid =>
      'Seu serviço debrid vai obter estes episódios';

  @override
  String titleDebridRefused(String service) {
    return '$service recusa o código';
  }

  @override
  String titleDebridRefusedWay(
    String settings,
    String accounts,
    String debrid,
  ) {
    return 'Insira-o de novo em $settings › $accounts › $debrid.';
  }

  @override
  String extRowMoved(String name) {
    return 'As atualizações agora vêm de $name';
  }

  @override
  String get extAboutProvider => 'Sobre este provedor';

  @override
  String extHubPaused(String system) {
    return '$system desativado · sem atualizações';
  }

  @override
  String get extNuvioSwitch => 'Scrapers do Nuvio';

  @override
  String get extNuvioOn =>
      'Encontram fontes para filmes e séries, junto com suas outras extensões.';

  @override
  String get extNuvioOff =>
      'Desativado: nenhum scraper é consultado. Nada é removido.';

  @override
  String get extLeftForgetOne => 'Excluir configurações';

  @override
  String get extLeftForget => 'Excluir configurações';

  @override
  String extLeftBehind(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString provedores deixaram configurações',
      one: '$countString provedor deixou configurações',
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
      other: '$countString deixaram configurações',
      one: '$countString deixou configurações',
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
      other: 'Excluir as configurações de $countString provedores?',
      one: 'Excluir as configurações de $countString provedor?',
    );
    return '$_temp0';
  }

  @override
  String get extLeftBody =>
      'As senhas também são excluídas. Não é possível desfazer.';

  @override
  String extLeftForgotten(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Configurações de $countString provedores excluídas',
      one: 'Configurações de $countString provedor excluídas',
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
          'Não foi possível excluir as configurações de $countString provedores',
      one: 'Não foi possível excluir as configurações de $countString provedor',
    );
    return '$_temp0';
  }

  @override
  String get extLeftNone => 'Não há mais configurações para excluir';

  @override
  String extHubUpdatingExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Atualizando $countString extensões…',
      one: 'Atualizando $countString extensão…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineExtensions => 'Off-line · instaladas funcionam';

  @override
  String get extHubAutomaticExtensions => 'Atualização automática';

  @override
  String extCountExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString extensões',
      one: '$countString extensão',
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
      other: 'Pesquisar em $countString extensões',
      one: 'Pesquisar em $countString extensão',
      zero: 'Pesquisar extensões',
    );
    return '$_temp0';
  }

  @override
  String extNoMatchExtensions(String query) {
    return 'Nenhuma extensão corresponde a “$query”';
  }

  @override
  String get extNothingInstalledExtensions =>
      'Nada instalado ainda. Abra um repositório abaixo para instalar extensões.';

  @override
  String get extFirstRunExtensionsTitle =>
      'Adicione um repositório para ter extensões';

  @override
  String get extFirstRunExtensionsBody =>
      'Os repositórios listam as extensões que você pode instalar. Cole um endereço ou digite um código.';

  @override
  String extRemoveRepoGoesExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Isso remove o repositório e as $countString extensões instaladas a partir dele.',
      one:
          'Isso remove o repositório e $countString extensão instalada a partir dele.',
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
      other: '$countString extensões ficam, mas não recebem mais atualizações.',
      one: '$countString extensão fica, mas não recebe mais atualizações.',
    );
    return '$_temp0';
  }

  @override
  String get extAboutExtension => 'Sobre esta extensão';

  @override
  String get extAboutScraper => 'Sobre este scraper';

  @override
  String extRemoveBodyBookmarks(String name) {
    return 'Os favoritos de $name ficam.';
  }

  @override
  String get extAddHelpLink =>
      'Cole um endereço ou um link cloudstreamrepo://, ou digite um código.';

  @override
  String get extAddsRepositories => 'Serve para adicionar repositórios';

  @override
  String extNamesAndMore(String names, int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$names e mais $countString';
  }

  @override
  String extRowNewerPaused(String version, String system) {
    return 'A versão $version está pronta. Ela é instalada quando $system estiver ativado.';
  }

  @override
  String extAddedBy(String name) {
    return 'Adicionado por $name';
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

    return 'Suporte ($countString)';
  }

  @override
  String get extWindowOpening => 'Abrindo as configurações…';

  @override
  String get extWindowOpeningMessages => 'Abrindo as mensagens…';

  @override
  String get extWindowNone => 'Não há mais uma janela de configurações';

  @override
  String get extWindowNoMessages => 'Não há mais mensagens';

  @override
  String get extWindowNotOpened => 'Não foi possível abrir a janela';

  @override
  String get extWindowApplying => 'Aplicando as configurações…';

  @override
  String get extWindowApplied => 'Configurações aplicadas';

  @override
  String get extWindowNotApplied => 'Salvo, mas a extensão não carrega agora';

  @override
  String get extWindowStopped => 'A janela parou';

  @override
  String extWhy(String what, String why) {
    return '$what: $why';
  }

  @override
  String get libraryOnlyOneHere =>
      'Este dispositivo tem pouca memória RAM e usa só um de cada';

  @override
  String get extFormPassword => 'Há uma senha salva';

  @override
  String get extFormPasswordShut =>
      'Há uma senha salva, mas ela não pode ser lida agora';

  @override
  String get extFormPasswordLost => 'A senha salva não pode mais ser lida';

  @override
  String get extFormPasswordReplace => 'Substituir';

  @override
  String get extFormPasswordRemove => 'Remover';

  @override
  String get extFormPasswordGoes => 'Será removida quando você salvar';

  @override
  String get extFormPasswordEmpty =>
      'Deixe o campo vazio para manter a senha salva.';

  @override
  String get extFormNoNumber => 'Isso não é um número';

  @override
  String get extFormNotChosen => 'Não escolhido';

  @override
  String get extFormDefaults => 'Usar os padrões';

  @override
  String get extFormShut =>
      'A senha salva não pode ser lida agora, porque o armazenamento protegido deste dispositivo não responde. Enquanto isso, este scraper não é executado.';

  @override
  String get extFormLost =>
      'Algumas das configurações salvas não podem mais ser lidas neste dispositivo. Este scraper não é executado até você inseri-las de novo e salvar.';

  @override
  String get extFormKeyShut =>
      'Não foi possível salvar: o armazenamento protegido deste dispositivo não responde. O que você mudou continua aqui. Tente novamente ou escolha “Salvar mesmo assim”: nesse caso, você precisará inserir de novo todas as outras senhas que salvou para scrapers.';

  @override
  String get extFormUnread =>
      'As configurações salvas não podem ser lidas agora. Elas foram mantidas.';

  @override
  String extFormNoFields(String reason) {
    return '$reason. As configurações salvas foram mantidas.';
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
      other: '$countString ativados',
      one: '$countString ativado',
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
      other: '$countString removidos',
      one: '$countString removido',
    );
    return '$_temp0';
  }

  @override
  String get extNotCheckedNow => 'não verificado';

  @override
  String extSearchHintScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Pesquisar em $countString scrapers',
      one: 'Pesquisar em $countString scraper',
      zero: 'Pesquisar scrapers',
    );
    return '$_temp0';
  }

  @override
  String extNoMatchScrapers(String query) {
    return 'Nenhum scraper corresponde a “$query”';
  }

  @override
  String get extNothingOn =>
      'Nenhum scraper está ativado. Abra um repositório abaixo para ativar alguns.';

  @override
  String get extFirstRunScrapersTitle =>
      'Adicione um repositório para ter scrapers';

  @override
  String get extFirstRunScrapersBody =>
      'Os repositórios listam os scrapers que você pode ativar. Cole o endereço de um deles.';

  @override
  String extHubUpdatingScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Atualizando $countString scrapers…',
      one: 'Atualizando $countString scraper…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineScrapers => 'Off-line · scrapers sem mudanças';

  @override
  String get extHubAutomaticScrapers => 'Atualização automática';

  @override
  String get extTest => 'Testar';

  @override
  String get extTesting => 'Testando…';

  @override
  String extTestSources(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString fontes',
      one: '$countString fonte',
    );
    return '$_temp0';
  }

  @override
  String extTestHeight(String height) {
    return 'até ${height}p';
  }

  @override
  String get extTestNone => 'Nenhuma fonte para o título de teste';

  @override
  String get extTestNoneWhy =>
      'Um scraper de um site pequeno ou regional pode simplesmente não ter esse título';

  @override
  String get extTestFailed => 'O teste falhou';

  @override
  String extTestFailedWhy(String reason) {
    return 'O teste falhou: $reason';
  }

  @override
  String get extPasswordMissing => 'Falta a senha';

  @override
  String get extPasswordMissingWhy =>
      'Este dispositivo não consegue ler a senha que foi salva. Insira-a de novo nas configurações do scraper.';

  @override
  String extLeftOut(String name) {
    return 'Não funciona junto com $name';
  }

  @override
  String get extLeftOutWhy =>
      'Só um dos dois pode ficar ativado. Para usar este, o outro precisa estar desativado';

  @override
  String get extBadgeOffByDefault => 'Desativado por padrão';

  @override
  String get extBadgeLimited => 'Limitado';

  @override
  String get extBadgeNotHere => 'Não é para este dispositivo';

  @override
  String get extMarkOffByDefault =>
      'O autor o deixa desativado até você ativar';

  @override
  String get extMarkLimited => 'Segundo o autor, encontra poucas fontes';

  @override
  String get extMarkNotHere =>
      'Foi feito para outros tipos de dispositivo, então não pode ser ativado aqui';

  @override
  String get extDetailFormats => 'Formatos';

  @override
  String get extTurnAllOn => 'Ativar todos';

  @override
  String get extTurnAllOff => 'Desativar todos';

  @override
  String extTurnedOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString scrapers ativados',
      one: '$countString scraper ativado',
      zero: 'Todos já estavam ativados',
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
      other: '$countString scrapers desativados',
      one: '$countString scraper desativado',
      zero: 'Todos já estavam desativados',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveScrapers =>
      'Os scrapers dele saem deste dispositivo, com as configurações e senhas. As configurações usadas também por um scraper de outro repositório ficam.';

  @override
  String extRemoveScrapersOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString dos scrapers deste repositório estão ativados.',
      one: '$countString dos scrapers deste repositório está ativado.',
      zero: 'Nenhum dos scrapers deste repositório está ativado.',
    );
    return '$_temp0';
  }

  @override
  String get extAddHelpAddress =>
      'Cole o endereço do manifesto de um repositório do Nuvio.';

  @override
  String get extAddFieldAddress => 'Endereço do repositório';

  @override
  String get libraryFolderLost =>
      'Será salvo nos arquivos do próprio SkyStream. O app não pode mais usar sua pasta de downloads anterior.';

  @override
  String migrationPartFailed(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'Não foi possível trazer suas configurações.',
      'secrets': 'Não foi possível trazer suas credenciais.',
      'history': 'Não foi possível trazer seu histórico de visualização.',
      'library': 'Não foi possível trazer seus favoritos.',
      'downloads': 'Não foi possível trazer seus downloads.',
      'extensionData':
          'Não foi possível trazer o que suas extensões tinham salvado.',
      'extensions': 'Não foi possível trazer suas extensões.',
      'other': 'Não foi possível trazer uma parte da sua biblioteca.',
    });
    return '$_temp0';
  }

  @override
  String get migrationPartHint =>
      'Tente novamente ou pule esta parte. Ela continua neste dispositivo.';

  @override
  String migrationStoppedAt(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'Parou nas suas configurações.',
      'secrets': 'Parou nas suas credenciais.',
      'history': 'Parou no seu histórico de visualização.',
      'library': 'Parou nos seus favoritos.',
      'downloads': 'Parou nos seus downloads.',
      'extensionData': 'Parou no que suas extensões tinham salvado.',
      'extensions': 'Parou nas suas extensões.',
      'other': 'Parou em uma parte da sua biblioteca.',
    });
    return '$_temp0 Tente novamente ou pule esta parte. Ela continua neste dispositivo.';
  }

  @override
  String get migrationStoppedAgain =>
      'Tente novamente ou pule o resto. Ele continua neste dispositivo.';

  @override
  String get migrationNoRoom => 'Não há mais espaço neste dispositivo.';

  @override
  String get migrationNoRoomHint =>
      'Libere espaço e tente novamente. Ou abra o SkyStream agora: ele tenta de novo na próxima vez que iniciar.';

  @override
  String get migrationNoRoomOnly => 'Libere espaço e tente novamente.';

  @override
  String get migrationNotRead =>
      'A atualização da sua biblioteca não terminou.';

  @override
  String get migrationNotReadHint =>
      'Tente novamente. Ou abra o SkyStream agora: ele tenta de novo na próxima vez que iniciar.';

  @override
  String get migrationTryAgain => 'Tentar novamente';

  @override
  String get migrationContinue => 'Pular esta parte';

  @override
  String get migrationContinueRest => 'Pular o resto';

  @override
  String get migrationNotNow => 'Agora não';

  @override
  String get importNewsTitle => 'Nem tudo veio da versão antiga';

  @override
  String importNewsPart(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'Configurações',
      'secrets': 'Credenciais',
      'history': 'Histórico de visualização',
      'library': 'Favoritos',
      'downloads': 'Downloads',
      'extensionData': 'O que as extensões tinham salvado',
      'extensions': 'Extensões',
      'other': 'Uma parte da sua biblioteca',
    });
    return '$_temp0';
  }

  @override
  String importNewsStays(String settings, String app) {
    return 'Os dados da versão antiga continuam neste dispositivo. Tente de novo agora ou mais tarde em $settings › $app.';
  }

  @override
  String importNewsExtensions(int count, String settings) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count extensões precisam ser instaladas de novo',
      one: '$count extensão precisa ser instalada de novo',
    );
    return '$_temp0 através de $settings.';
  }

  @override
  String importNewsSignIns(String settings, String accounts) {
    return 'Se você usava serviços de acompanhamento, entre neles novamente em $settings › $accounts.';
  }

  @override
  String get homeNoPageBody =>
      'Suas extensões não têm uma página para o Início. Encontre títulos em Explorar ou em Pesquisar.';

  @override
  String get extAddonsTitle => 'Seus complementos';

  @override
  String get extAddonsOrder =>
      'Consultados nesta ordem. Os detalhes de um título vêm do primeiro que os tiver.';

  @override
  String get extAddonsNone =>
      'Nenhum complemento ainda. Adicione um pelo endereço ou escolha um abaixo.';

  @override
  String get extAddonLink => 'Link do complemento';

  @override
  String get extAddonHelp =>
      'Cole o endereço de um complemento ou o link stremio:// dele. Depois de configurar um no site dele, copie o link do botão “Install”.';

  @override
  String get extAddonCatalogs => 'Catálogos';

  @override
  String extAddonAnswered(String when) {
    return 'Respondeu $when';
  }

  @override
  String extAddonNoAnswer(String when, String reason) {
    return 'Falhou $when: $reason';
  }

  @override
  String get extAddonNeedsSetup => 'Não configurado';

  @override
  String get extAddonOffHelps =>
      'Desativado. Ainda fornece detalhes e pesquisa a outros complementos.';

  @override
  String get extAddonSetUp => 'Configurar';

  @override
  String extAddonSetUpNamed(String name) {
    return 'Configurar $name';
  }

  @override
  String extAddonSetUpElsewhere(String host) {
    return 'Configure-o em $host, pelo celular ou computador, e depois adicione o link que receber.';
  }

  @override
  String get extAddonConfigure => 'Configurar no navegador';

  @override
  String get extAddonAgain => 'Adicionar de novo';

  @override
  String extAddonAgainNamed(String name) {
    return 'Adicionar $name de novo';
  }

  @override
  String extAddonPriority(int place, int count) {
    return 'Prioridade $place de $count';
  }

  @override
  String get extAddonMoveUp => 'Mover para cima';

  @override
  String get extAddonMoveDown => 'Mover para baixo';

  @override
  String get extAddonCheck => 'Verificar este complemento';

  @override
  String get extAddonHelps => 'Ajudar outros complementos';

  @override
  String get extAddonHelpsLine =>
      'Fornece detalhes e pesquisa quando outros complementos não têm. Sem isso, alguns títulos não abrem.';

  @override
  String get extAddonRemoveBody =>
      'Os catálogos e as fontes dele saem. Os títulos que você salvou dele ficam e abrem se outro complemento os tiver.';

  @override
  String get extAddonRemoveHelps =>
      'Ainda fornece detalhes e pesquisa a outros complementos.';

  @override
  String extAddonReplaced(String name) {
    return '$name atualizado. A nova configuração substituiu a antiga.';
  }

  @override
  String get extAddonServer => 'Servidor';

  @override
  String get extAddonGives => 'O que oferece';

  @override
  String get extAddonAbout => 'Sobre este complemento';

  @override
  String extAddonSearchHint(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Pesquisar em $count complementos',
      one: 'Pesquisar em $count complemento',
      zero: 'Pesquisar um complemento',
    );
    return '$_temp0';
  }

  @override
  String extAddonNoMatch(String query) {
    return 'Nenhum complemento corresponde a “$query”';
  }

  @override
  String get extAboutCinemeta =>
      'As listas de filmes e séries do próprio Stremio, com detalhes';

  @override
  String get extAboutOpenSubtitles => 'Legendas em muitos idiomas';

  @override
  String get extDiscoverTitle => 'Descobrir';

  @override
  String extDiscoverFailed(String reason) {
    return 'A lista Descobrir não carregou: $reason';
  }

  @override
  String get extDiscoverEmpty => 'A lista do Stremio está vazia no momento.';

  @override
  String get extDiscoverOffline =>
      'Você está off-line. Tente novamente quando tiver conexão.';

  @override
  String get extDiscoverUnread =>
      'Não foi possível ler a lista do Stremio. Tente novamente mais tarde.';

  @override
  String extHubCheckingAddons(int done, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: 'Verificando $done de $total complementos…',
      one: 'Verificando $total complemento…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineAddons => 'Off-line · precisam de conexão';

  @override
  String extHubNotCheckedAddons(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Falha ao verificar $count complementos',
      one: 'Falha ao verificar $count complemento',
    );
    return '$_temp0';
  }

  @override
  String get extHubAutomaticAddons => 'Atualização automática';

  @override
  String get extUpdateWebView => 'Atualizar WebView';

  @override
  String get libraryAllDownloads => 'Todos os downloads';

  @override
  String extHomeShows(String name) {
    return 'O Início agora mostra $name';
  }

  @override
  String get extAddonOnExplore => 'Os catálogos dele estão em Explorar';

  @override
  String get extensionPageAsks => 'Uma página da web';

  @override
  String get extListInstalled => 'Tudo o que está instalado';

  @override
  String get extReposInUse => 'Em uso';

  @override
  String get extReposMore => 'Outros repositórios';

  @override
  String extSearchRepositories(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Pesquisar em $countString repositórios',
      one: 'Pesquisar em $countString repositório',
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
      other: '$countString de $totalString ativados',
      one: '$countString de $totalString ativado',
    );
    return '$_temp0';
  }

  @override
  String playerSubtitleKeyRefused(
    String service,
    String settings,
    String accounts,
  ) {
    return '$service não aceita sua chave. Insira-a de novo em $settings › $accounts.';
  }

  @override
  String playerSubtitleSignInRefused(
    String service,
    String settings,
    String accounts,
  ) {
    return '$service não aceita seu nome ou sua senha. Insira-os de novo em $settings › $accounts.';
  }

  @override
  String get extReposFollowed => 'Listas seguidas';

  @override
  String playerQualityLoweredSlow(String quality, String better) {
    return 'Agora em $quality. A conexão é lenta demais para $better.';
  }

  @override
  String playerSourceChangedSlow(String source, String before) {
    return 'Agora na fonte $source. $before demorava demais para carregar.';
  }

  @override
  String playerTooSlowOffer(String options, String tab) {
    return 'Esta fonte carrega devagar demais. Outras: $options › $tab';
  }

  @override
  String playOnDevice(String name) {
    return 'Reproduzir em $name';
  }

  @override
  String playOnSent(String name) {
    return 'Enviado para $name';
  }

  @override
  String playOnNotReached(String name) {
    return '$name não responde. Abra o SkyStream lá; os dois precisam estar na mesma rede Wi-Fi.';
  }

  @override
  String playOnRefused(String name) {
    return '$name não conseguiu abrir este título.';
  }

  @override
  String get phoneRemote => 'Controle pelo celular';

  @override
  String get phoneRemoteLineHere =>
      'Use um celular para controlar o SkyStream aqui';

  @override
  String get phoneRemoteLinePhone =>
      'Controle o SkyStream na TV ou no computador';

  @override
  String get remoteAllow => 'Permitir que celulares controlem o SkyStream';

  @override
  String get remoteAllowLine => 'Pela sua rede doméstica, sem internet';

  @override
  String get remoteStepNetwork => 'Conecte o celular à mesma rede doméstica.';

  @override
  String remoteStepOpen(String settings, String page) {
    return 'No celular, abra o SkyStream e vá em $settings › $page.';
  }

  @override
  String remoteStepChoose(String name) {
    return 'Escolha $name lá e digite este código:';
  }

  @override
  String get remoteScan => 'Ou escaneie este QR code com a câmera do celular.';

  @override
  String get remoteQrCode => 'QR code para conectar um celular';

  @override
  String remoteAddressHere(String address) {
    return 'O celular não o encontra? Digite este endereço nele: $address';
  }

  @override
  String get remoteCodeSpent => 'Foram recebidos muitos códigos errados.';

  @override
  String get remotePhones => 'Celulares';

  @override
  String get remotePhoneUnnamed => 'Um celular';

  @override
  String get remoteForgetPhone =>
      'Ele não poderá controlar o SkyStream aqui até você conectá-lo de novo.';

  @override
  String get remoteForgetDevice =>
      'Este celular não poderá controlar esse dispositivo até você conectar os dois de novo.';

  @override
  String get remoteNotSeen =>
      'Os celulares não conseguem encontrar este dispositivo sozinhos. Digite o endereço dele no celular.';

  @override
  String get remoteNotAllowed =>
      'O SkyStream não tem permissão para procurar dispositivos na sua rede. Permita isso nos ajustes deste dispositivo, em Rede Local.';

  @override
  String get remoteNotOpened =>
      'Não foi possível ativar o controle pelo celular.';

  @override
  String get remoteNoNetwork =>
      'Este dispositivo não está em uma rede doméstica.';

  @override
  String get remoteWindows =>
      'Nenhum celular consegue se conectar? Defina esta rede como privada no Windows. Se não for suficiente, um administrador precisa permitir o SkyStream no firewall.';

  @override
  String get remoteYourDevices => 'Seus dispositivos';

  @override
  String get remoteNearby => 'Nesta rede';

  @override
  String get remoteLooking => 'Procurando TVs e computadores…';

  @override
  String remoteHowTo(String settings, String page) {
    return 'Na TV ou no computador, abra o SkyStream, vá em $settings › $page e ative a opção. Os dois dispositivos precisam estar na mesma rede Wi-Fi. Não funciona em redes que isolam os dispositivos, como as de hotéis.';
  }

  @override
  String get remoteTypeAddress => 'Digitar um endereço';

  @override
  String get remoteTypeAddressLine =>
      'Fica na TV ou no computador, abaixo do código';

  @override
  String get remoteAddress => 'Endereço';

  @override
  String get remoteAddressWrong =>
      'Esse não é um endereço de uma rede doméstica';

  @override
  String get remoteNobodyThere => 'O SkyStream não responde neste endereço';

  @override
  String remoteCodeHelp(String name) {
    return 'Digite os seis dígitos mostrados em $name.';
  }

  @override
  String get remoteConnect => 'Conectar';

  @override
  String remoteInvite(String name) {
    return 'Conectar este celular a $name?';
  }

  @override
  String get remoteInviteBody => 'Depois, ele poderá controlar o SkyStream lá.';

  @override
  String remoteInviteKnown(String name) {
    return 'Já existe uma conexão com $name. Só conecte de novo se você acabou de escanear o código na tela desse dispositivo.';
  }

  @override
  String get remoteWrongCode =>
      'O código está errado. Olhe a tela e digite de novo.';

  @override
  String remoteShowsNone(String name, String settings, String page) {
    return '$name não está mostrando nenhum código. Abra $settings › $page lá.';
  }

  @override
  String remoteBusy(String name) {
    return '$name está se conectando a outro celular. Tente novamente daqui a pouco.';
  }

  @override
  String remoteForgotten(String name) {
    return '$name não reconhece mais este celular. Conecte-o de novo.';
  }

  @override
  String remoteVersions(String name) {
    return 'Atualize o SkyStream neste celular e em $name.';
  }

  @override
  String remoteConnecting(String name) {
    return 'Conectando a $name…';
  }

  @override
  String remotePlayingOn(String name) {
    return 'Reproduzindo em $name';
  }

  @override
  String remoteTitleLooking(String title) {
    return 'Procurando $title…';
  }

  @override
  String remoteTitleMissing(String title) {
    return 'Nenhuma das suas extensões tem $title.';
  }

  @override
  String get remoteButtons => 'Botões';

  @override
  String get remoteKeyboard => 'Teclado';

  @override
  String remoteTypeOn(String name) {
    return 'Digitar em $name';
  }

  @override
  String get remoteTypeHidden => 'O que já está escrito lá não aparece aqui.';

  @override
  String get remoteUp => 'Para cima';

  @override
  String get remoteDown => 'Para baixo';

  @override
  String get profiles => 'Perfis';

  @override
  String get profilesLine => 'Cada pessoa com seu histórico e seus favoritos';

  @override
  String get profilesNote =>
      'Cada perfil tem histórico, favoritos e contas de acompanhamento próprios.';

  @override
  String get profilesSwitch =>
      'Para trocar de perfil, pressione a imagem no topo do Início.';

  @override
  String get profileSwitch => 'Trocar de perfil';

  @override
  String get profileWho => 'Quem está assistindo?';

  @override
  String get profileAdd => 'Adicionar perfil';

  @override
  String get profilesEdit => 'Editar perfis';

  @override
  String get profileEdit => 'Editar perfil';

  @override
  String get profileFirst => 'Perfil 1';

  @override
  String profileLocked(String name) {
    return '$name, com PIN';
  }

  @override
  String get profileName => 'Nome';

  @override
  String get profileNameNeeded => 'Digite um nome';

  @override
  String profileNameLong(int count) {
    return 'No máximo $count caracteres';
  }

  @override
  String profilesFull(int count) {
    return 'Cabem $count perfis neste dispositivo';
  }

  @override
  String get profilePin => 'PIN';

  @override
  String get profilePinAsked => 'Pedido ao abrir este perfil';

  @override
  String get profilePinChange => 'Alterar PIN';

  @override
  String profilePinOf(String name) {
    return 'PIN de $name';
  }

  @override
  String get profilePinChoose => 'Escolha um PIN';

  @override
  String get profilePinAgain => 'Digite mais uma vez';

  @override
  String get profilePinDiffers =>
      'Os dois PINs não são iguais. Escolha de novo.';

  @override
  String get profilePinNote => 'Quatro dígitos';

  @override
  String profilePinWrong(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'PIN incorreto. Restam $count tentativas',
      one: 'PIN incorreto. Resta $count tentativa',
    );
    return '$_temp0';
  }

  @override
  String profilePinWait(String time) {
    return 'Muitos PINs incorretos. Tente novamente em $time';
  }

  @override
  String profilePinDigits(int count, int all) {
    return '$count de $all dígitos';
  }

  @override
  String get profilePinDelete => 'Apagar o último dígito';

  @override
  String get profilePinForgot => 'Esqueceu o PIN?';

  @override
  String profileForgetTitle(String name) {
    return 'Remover o perfil $name deste dispositivo?';
  }

  @override
  String profileEmptyTitle(String name) {
    return 'Esvaziar o perfil $name neste dispositivo?';
  }

  @override
  String get profileForgetBody =>
      'Um PIN esquecido não pode ser mostrado nem ignorado. O histórico, os favoritos e as marcas de assistido do perfil, e as credenciais dele para os serviços de acompanhamento, serão excluídos deste dispositivo.';

  @override
  String get profileForget => 'Remover';

  @override
  String get profileEmpty => 'Esvaziar';

  @override
  String get profileDelete => 'Excluir perfil';

  @override
  String profileDeleteTitle(String name) {
    return 'Excluir o perfil $name?';
  }

  @override
  String get profilesResetOthers =>
      'Os outros perfis deste dispositivo serão excluídos, com tudo o que há neles.';

  @override
  String get profileDeleteBody =>
      'O histórico, os favoritos e as marcas de assistido do perfil, e as credenciais dele para os serviços de acompanhamento, serão excluídos, também nos seus outros dispositivos se eles estiverem sincronizados.';

  @override
  String get profileKeptApart => 'Separado por perfil';

  @override
  String get profileOwnHistory => 'Histórico, favoritos e marcas de assistido';

  @override
  String get profileOwnHistoryNote => 'Cada perfil tem os seus';

  @override
  String get profileOwnTrackers => 'Contas de acompanhamento';

  @override
  String get profileShared =>
      'As extensões, os downloads e as configurações do app são os mesmos para todos neste dispositivo.';

  @override
  String get profilePinIsALock =>
      'Um PIN impede que outras pessoas abram um perfil. Ele não criptografa nada.';

  @override
  String get profileFaceSmile => 'Sorrindo';

  @override
  String get profileFaceLaugh => 'Rindo';

  @override
  String get profileFaceShades => 'De óculos escuros';

  @override
  String get profileFaceSurprise => 'Com cara de surpresa';

  @override
  String get profileFaceSquint => 'De olhos bem apertados';

  @override
  String get profileFaceWink => 'Dando uma piscadinha';

  @override
  String get profileFaceSleep => 'Dormindo';

  @override
  String get profileFaceTongue => 'Mostrando a língua';

  @override
  String get backupAndSync => 'Backup e sincronização';

  @override
  String get backupAndSyncLine =>
      'Salve seus dados em um arquivo ou recupere-os';

  @override
  String get backupAndSyncLineBoth =>
      'Seus dados em todos os dispositivos ou em arquivo';

  @override
  String get backup => 'Backup';

  @override
  String get backupSave => 'Salvar um backup';

  @override
  String get backupSaveLine =>
      'Histórico, favoritos, extensões e configurações em um só arquivo';

  @override
  String get backupRestoreFrom => 'Restaurar de um arquivo';

  @override
  String get backupRestoreFromLine => 'Primeiro você vê o que há nele';

  @override
  String get backupUndo => 'Desfazer a última restauração';

  @override
  String get backupUndoLine => 'Possível até o SkyStream ser fechado';

  @override
  String get backupProtect => 'Proteger com senha';

  @override
  String get backupOpenNote =>
      'Qualquer pessoa que tenha o arquivo pode lê-lo. Por isso, suas credenciais, suas chaves API, os endereços dos complementos e o que as extensões guardaram ficam de fora.';

  @override
  String get backupSealedNote =>
      'Tudo vai para o arquivo, inclusive suas credenciais. Sem a senha, ninguém consegue abri-lo. Não há como redefinir a senha.';

  @override
  String get backupPasswordAgain => 'Senha, mais uma vez';

  @override
  String backupPasswordShort(int count) {
    return 'No mínimo $count caracteres';
  }

  @override
  String get backupPasswordDiffers => 'As duas senhas não são iguais';

  @override
  String get backupNobody => 'Marque um perfil';

  @override
  String get backupSaveShort =>
      'Uma credencial ou uma chave não pôde ser lida e está faltando no arquivo.';

  @override
  String get backupSaved => 'Backup salvo';

  @override
  String get backupSaveFailed => 'Não foi possível salvar o backup';

  @override
  String backupNoneFound(String folder) {
    return 'O SkyStream não vê nenhum backup em $folder';
  }

  @override
  String get backupOtherFile => 'Escolher outro arquivo';

  @override
  String get backupNoWindow =>
      'Este dispositivo não tem uma janela para escolher arquivos.';

  @override
  String get backupNotOne => 'Este arquivo não é um backup do SkyStream.';

  @override
  String get backupNewer =>
      'Este backup é de uma versão mais nova do SkyStream. Atualize o app primeiro.';

  @override
  String get backupDamaged => 'Este backup está danificado ou incompleto.';

  @override
  String get backupTooLarge => 'Isso é grande demais para um backup.';

  @override
  String get backupOpenHelp =>
      'Este backup está protegido. Digite a senha com que ele foi salvo.';

  @override
  String get backupOpen => 'Abrir backup';

  @override
  String get backupWrongPassword => 'Essa não é a senha deste backup';

  @override
  String get backupRestore => 'Restaurar';

  @override
  String backupFrom(String system, String date) {
    return 'Backup do SkyStream ($system), $date';
  }

  @override
  String backupFromDate(String date) {
    return 'Backup do SkyStream, $date';
  }

  @override
  String get backupTrust =>
      'Restaure apenas um backup que você fez ou em que confia.';

  @override
  String get backupHistory => 'Histórico e marcas de assistido';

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
      other: '$count episódios',
      one: '$count episódio',
    );
    return '$_temp0';
  }

  @override
  String backupRepositories(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count repositórios',
      one: '$count repositório',
    );
    return '$_temp0';
  }

  @override
  String get backupSettingsHold => 'Player, legendas, rede e mais';

  @override
  String get backupAccountsHold => 'Credenciais, senhas e chaves API';

  @override
  String get backupAccountsNone => 'Só em um backup com senha';

  @override
  String get backupNone => 'Nada neste backup';

  @override
  String get backupHere => 'O que está neste dispositivo agora';

  @override
  String get backupKeep => 'Manter e adicionar';

  @override
  String get backupKeepNote =>
      'Tudo o que está aqui fica. Se algo estiver nos dois lugares, vale o mais recente.';

  @override
  String get backupReplace => 'Substituir';

  @override
  String get backupNotWhole =>
      'Uma parte deste arquivo está faltando ou não pode ser lida. Por isso, ele só pode ser adicionado ao que está aqui, e nada é substituído.';

  @override
  String get backupReplaceNote =>
      'O que você marcar ficará como está no backup. O que o backup não tiver será excluído deste dispositivo.';

  @override
  String get backupReplaceTitle => 'Substituir o que está aqui?';

  @override
  String get backupCanUndo =>
      'Você pode desfazer isso até o SkyStream ser fechado.';

  @override
  String get backupRestored => 'Backup restaurado';

  @override
  String backupAdded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count itens adicionados',
      one: '$count item adicionado',
    );
    return '$_temp0';
  }

  @override
  String backupChanged(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count alterados',
      one: '$count alterado',
    );
    return '$_temp0';
  }

  @override
  String backupRemoved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count excluídos',
      one: '$count excluído',
    );
    return '$_temp0';
  }

  @override
  String get backupNothingNew => 'Tudo já estava aqui.';

  @override
  String backupUnread(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Não foi possível ler $count itens.',
      one: 'Não foi possível ler $count item.',
    );
    return '$_temp0';
  }

  @override
  String backupAddonsByHand(String names) {
    return 'Você precisa adicionar de novo estes repositórios e complementos, os endereços deles não estão no arquivo: $names';
  }

  @override
  String get backupStartsAnew =>
      'O SkyStream vai reiniciar agora para que as credenciais passem a valer.';

  @override
  String get backupRestoreFailed =>
      'Nem tudo foi restaurado. Tente novamente ou desfaça a restauração em Backup e sincronização.';

  @override
  String get backupUndoTitle => 'Desfazer a última restauração?';

  @override
  String get backupUndoBody =>
      'O que o backup trouxe ou alterou volta a ser como era antes. O que você alterou desde então fica. As extensões que foram instaladas também ficam.';

  @override
  String get backupUndoKeepsAccounts =>
      'Suas credenciais ficam como estão agora, porque nem todas puderam ser lidas antes da restauração.';

  @override
  String get backupUndone => 'Restauração desfeita';

  @override
  String get collections => 'Coleções';

  @override
  String get collectionsAllBookmarks => 'Todos os favoritos';

  @override
  String get collectionNew => 'Nova coleção';

  @override
  String get collectionAdd => 'Adicionar a uma coleção';

  @override
  String collectionTitles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count títulos',
      one: '$count título',
      zero: 'Nenhum título ainda',
    );
    return '$_temp0';
  }

  @override
  String get collectionName => 'Nome';

  @override
  String collectionNameFault(int count) {
    return 'Dê um nome de até $count caracteres.';
  }

  @override
  String get collectionRename => 'Renomear';

  @override
  String get collectionChangeOrder => 'Alterar a ordem';

  @override
  String get collectionOrderByRemote =>
      'Pressione OK para pegar um título, mova-o com as setas e pressione OK de novo.';

  @override
  String get fieldPressOk => 'Pressione OK para digitar';

  @override
  String get collectionOrderByHand =>
      'Arraste os títulos para a ordem que preferir.';

  @override
  String collectionPlace(int number, int count) {
    return '$number de $count';
  }

  @override
  String collectionDeleteAsk(String name) {
    return 'Excluir “$name”?';
  }

  @override
  String get collectionDeleteKeeps =>
      'Os títulos continuam nos seus favoritos.';

  @override
  String get collectionTakeOut => 'Remover desta coleção';

  @override
  String collectionAdded(String name) {
    return 'Adicionado a “$name”';
  }

  @override
  String collectionTakenOut(String name) {
    return 'Removido de “$name”';
  }

  @override
  String get collectionEmpty =>
      'Para adicionar um título, escolha “Adicionar a uma coleção” no menu dele.';

  @override
  String get sync => 'Sincronização';

  @override
  String get syncLine =>
      'Histórico, favoritos, marcas de assistido, extensões e configurações. Tudo é criptografado antes de sair deste dispositivo.';

  @override
  String get syncLater =>
      'No momento, não é possível acessar o servidor. O app vai tentar de novo sozinho.';

  @override
  String get syncWaiting =>
      'Conectado. Abra o SkyStream também no seu outro dispositivo, para que os dados dele possam chegar aqui.';

  @override
  String get syncGone =>
      'A sincronização foi encerrada: em outro dispositivo, ou porque este ficou muito tempo sem ser usado. O que está aqui fica. Para continuar, ative a sincronização de novo ou insira um código.';

  @override
  String get syncTooOld =>
      'Outro dispositivo tem uma versão mais nova do SkyStream. Atualize o app neste para continuar sincronizando.';

  @override
  String get syncStuck =>
      'A sincronização não pode continuar: o cofre de senhas deste dispositivo está bloqueado ou não há mais espaço. O app vai tentar de novo sozinho.';

  @override
  String get syncHeld =>
      'A sincronização está em pausa, porque o SkyStream não iniciou direito da última vez. Feche o app, abra-o de novo e tente outra vez.';

  @override
  String get syncNotKept =>
      'Este dispositivo não conseguiu guardar a chave da sincronização. O cofre de senhas dele pode estar bloqueado: desbloqueie-o ou reinicie o dispositivo e tente novamente.';

  @override
  String get syncKeyUnprotected =>
      'O armazenamento protegido deste dispositivo não aceita a chave da sincronização do SkyStream, por isso ela fica no arquivo de configurações do app. Quem ler esse arquivo, como outros programas podem fazer em um Mac, pode ver e alterar o que seus dispositivos compartilham.';

  @override
  String get syncYourDevices => 'Seus dispositivos';

  @override
  String syncSynced(String when) {
    return 'Sincronizado $when';
  }

  @override
  String get syncThisDevice => 'Este dispositivo';

  @override
  String get syncPhone => 'Celular';

  @override
  String get syncTablet => 'Tablet';

  @override
  String get syncTv => 'TV';

  @override
  String get syncComputer => 'Computador';

  @override
  String get syncAdd => 'Adicionar dispositivo';

  @override
  String get syncAddLine => 'Mostra um código para escanear ou digitar';

  @override
  String get syncPicture => 'QR code com o código escrito ao lado';

  @override
  String get syncScan => 'Escaneie este QR code com o outro dispositivo';

  @override
  String syncOrType(String settings, String page, String enter) {
    return 'Ou, nesse dispositivo, vá em $settings › $page › $enter e digite este código:';
  }

  @override
  String get syncOnce => 'Funciona uma única vez, nos próximos 10 minutos';

  @override
  String get syncRanOut => 'Este código expirou.';

  @override
  String syncCame(String name) {
    return 'Dispositivo conectado: $name';
  }

  @override
  String get syncEnter => 'Inserir código';

  @override
  String get syncEnterLine => 'De um dispositivo que tem seus dados';

  @override
  String syncEnterHelp(String settings, String page, String add) {
    return 'No dispositivo que tem seus dados, vá em $settings › $page › $add. Depois, digite aqui o código que ele mostra.';
  }

  @override
  String get syncConnecting => 'Conectando… Isso pode levar alguns segundos.';

  @override
  String get syncCodeShort =>
      'Um código tem 12 caracteres, entre letras e números';

  @override
  String get syncCodeWrong =>
      'Este código não funciona, ou não funciona mais. Cada código serve uma única vez, por 10 minutos: mostre um novo no outro dispositivo.';

  @override
  String get syncTooMany =>
      'Muitas tentativas a partir da sua rede. Espere uma hora e tente novamente.';

  @override
  String get syncTooManyToday =>
      'Muitas tentativas a partir da sua rede por hoje. Tente novamente amanhã.';

  @override
  String get syncFull =>
      'No momento, o servidor não tem lugar para novos dispositivos. Tente novamente outro dia.';

  @override
  String get syncUnreachable =>
      'Não foi possível acessar o servidor. Verifique sua conexão ou tente novamente mais tarde. Nada foi alterado.';

  @override
  String get syncAskTitle =>
      'Compartilhar seus dados com os dispositivos vinculados a este código?';

  @override
  String get syncAskShared =>
      'A partir de agora, este dispositivo e os vinculados ao código vão compartilhar entre si histórico, favoritos, marcas de assistido, perfis, extensões e configurações.';

  @override
  String get syncAskHistories =>
      'O histórico deste dispositivo e o dos outros serão unidos e não poderão mais ser separados.';

  @override
  String syncAskProfile(String name) {
    return 'O perfil $name e o primeiro perfil dos outros dispositivos vão virar um só. Os históricos dos dois serão unidos e não poderão mais ser separados.';
  }

  @override
  String get syncAskStays =>
      'As credenciais, as chaves, as senhas e os downloads ficam neste dispositivo.';

  @override
  String get syncAskOwn =>
      'Só continue se este código estiver em um dispositivo seu, que está na sua frente. Se alguém enviou o código para você, essa pessoa veria o que você assiste e poderia alterar isso, e as extensões dela viriam para este dispositivo.';

  @override
  String get syncConnect => 'Conectar';

  @override
  String get syncJoined =>
      'Conectado. O que está nos seus outros dispositivos vai chegar em segundo plano.';

  @override
  String get syncAlready => 'Este dispositivo já sincroniza com outros';

  @override
  String syncAlreadyLine(String sync) {
    return 'Para conectá-lo a outros dispositivos, desative primeiro “$sync” aqui.';
  }

  @override
  String get syncOffTitle => 'Desativar a sincronização?';

  @override
  String get syncOffLine =>
      'O que está neste dispositivo fica aqui, e os outros continuam sem ele. Você também pode encerrar a sincronização em todos os dispositivos: nesse caso, o que o servidor guarda é excluído.';

  @override
  String get syncOffHere => 'Só aqui';

  @override
  String get syncOffAll => 'Em todos os dispositivos';

  @override
  String get syncAddons => 'Para adicionar à mão';

  @override
  String syncAddonsBody(String page, String names) {
    return 'Os endereços deles podem conter uma chave pessoal, por isso eles não são sincronizados. Adicione-os em $page: $names';
  }

  @override
  String get backupOthersToo =>
      'Seus outros dispositivos que sincronizam com este também mudam.';

  @override
  String backupSyncIsEasier(String sync) {
    return 'Para levar seus dados para outro dispositivo, é mais fácil usar “$sync”: não precisa de nenhum arquivo.';
  }

  @override
  String get settingsResetEndsSync =>
      'A sincronização termina neste dispositivo. Seus outros dispositivos mantêm o que têm.';

  @override
  String get backupUndoConfirm => 'Desfazer restauração';

  @override
  String get discordStatus => 'Status do Discord';

  @override
  String get discordStatusLine =>
      'Mostra aos amigos no Discord o que você está assistindo';

  @override
  String get forYou => 'Para você';

  @override
  String get forYouLine =>
      'Uma lista no Início, escolhida a partir do que você assiste e dos seus favoritos';

  @override
  String get notInterested => 'Não tenho interesse';

  @override
  String accountPageHelpOpen(String service) {
    return 'Abra a página do $service e autorize o SkyStream.';
  }

  @override
  String get accountPageHelpTv =>
      'Escaneie o QR code com o celular, ou acesse o endereço em qualquer dispositivo. Depois, autorize o SkyStream.';

  @override
  String accountPageNoBrowser(String address) {
    return 'Nenhum navegador abriu. Acesse $address em qualquer dispositivo.';
  }

  @override
  String get accountTmdbKeeps =>
      'Sua lista para assistir e suas notas ficam no TMDB.';

  @override
  String get tmdbWatchlist => 'Para assistir (TMDB)';

  @override
  String get tmdbWatchlistAdd => 'Adicionar à lista para assistir do TMDB';

  @override
  String get tmdbWatchlistRemove => 'Remover da lista para assistir do TMDB';

  @override
  String get tmdbWatchlistEmpty =>
      'Para adicionar um título, escolha “Adicionar à lista para assistir do TMDB” no menu dele.';

  @override
  String get tmdbRate => 'Avaliar no TMDB';

  @override
  String get tmdbRatingRemove => 'Remover nota';

  @override
  String get tmdbRatingRemoved => 'Nota removida';

  @override
  String tmdbStars(int count) {
    return '$count de 10 estrelas';
  }

  @override
  String get debridServiceNames => 'Real-Debrid, AllDebrid, TorBox';

  @override
  String get importNewsDone => 'Agora está tudo aqui';

  @override
  String get importNewsNotThisTime => 'Também não deu certo desta vez';

  @override
  String get importNewsStartsAnew =>
      'O SkyStream vai reiniciar agora para mostrar o que foi transferido.';

  @override
  String get titleOfflineSaved => 'Off-line · seus downloads';

  @override
  String get server => 'Servidor';

  @override
  String get serverLineOurs =>
      'A sincronização e “Assistir em grupo” usam o servidor do SkyStream';

  @override
  String serverLineOwn(String server) {
    return 'A sincronização e “Assistir em grupo” usam $server';
  }

  @override
  String get serverLineNone =>
      'Para a sincronização e “Assistir em grupo”: um servidor próprio';

  @override
  String get serverHelp =>
      'O SkyStream criptografa tudo antes que saia deste dispositivo. Se não quiser usar o servidor do SkyStream, você pode colocar um seu no ar de graça.';

  @override
  String get serverGuide => 'Como criar um';

  @override
  String get serverUse => 'Usar este servidor';

  @override
  String get serverUseOurs => 'Usar o servidor do SkyStream';

  @override
  String get serverWantsHttps =>
      'Fora da sua rede doméstica, o endereço precisa começar com https://.';

  @override
  String get serverNotReached =>
      'O servidor não responde. Verifique o endereço e sua conexão.';

  @override
  String get serverOther =>
      'Existe algo nesse endereço, mas não é um servidor para o SkyStream.';

  @override
  String get serverUnready =>
      'Este servidor não está totalmente configurado ou é antigo demais. Execute a instalação dele no computador de novo.';

  @override
  String get serverMoveTitle =>
      'Sair da sincronização atual deste dispositivo?';

  @override
  String get serverMoveBody =>
      'Este dispositivo começa uma nova sincronização pelo outro servidor. O que está neste dispositivo fica. Seus outros dispositivos continuam juntos sem ele. Depois, adicione-os à nova sincronização.';

  @override
  String syncAskServer(String server) {
    return 'A sincronização dos outros dispositivos usa o servidor $server, e não o do SkyStream. Este dispositivo passa então a usar esse servidor também, inclusive para assistir em grupo.';
  }

  @override
  String get syncAskServerOurs =>
      'A sincronização dos outros dispositivos usa o servidor do SkyStream. Este dispositivo volta então a usá-lo, inclusive para assistir em grupo.';

  @override
  String syncOtherServer(String server) {
    return 'Se o seu outro dispositivo usa outro servidor, escolha primeiro o mesmo aqui, em “$server”.';
  }

  @override
  String syncAddServer(String row, String server) {
    return 'Se for digitar o código, informe antes lá, em “$row”, este servidor: $server';
  }

  @override
  String partyAskTitle(String server) {
    return 'Conectar a $server?';
  }

  @override
  String get partyAskBody =>
      'Este grupo não está no servidor do SkyStream, mas em um que alguém mantém por conta própria. Quem o mantém vê seu endereço de internet e quando você está presente, mas não os títulos, os nomes nem as mensagens. Continue apenas se souber quem convidou você.';

  @override
  String partyOn(String server) {
    return 'Este grupo está no servidor $server.';
  }

  @override
  String get partyInviteLine =>
      'Envie o convite aos outros ou deixe que escaneiem a imagem. O código sozinho não basta.';

  @override
  String get partyInviteCopy => 'Copiar convite';

  @override
  String partyInvitationLink(String title, String link) {
    return 'Assista $title comigo no SkyStream. Abra este link, ou abra as Configurações no SkyStream, escolha “Participar com um código” e cole-o lá: $link';
  }

  @override
  String get partyPasteInvitation =>
      'Se o grupo estiver em um servidor próprio, cole aqui o convite completo.';

  @override
  String get partyTryOurs => 'Procurar no servidor do SkyStream';

  @override
  String get titleDownloadOnMobileData => 'Você está usando dados móveis.';
}
