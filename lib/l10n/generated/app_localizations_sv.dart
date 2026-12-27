// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Swedish (`sv`).
class AppLocalizationsSv extends AppLocalizations {
  AppLocalizationsSv([String locale = 'sv']) : super(locale);

  @override
  String get appTitle => 'SkyStream';

  @override
  String get languageName => 'Svenska';

  @override
  String get home => 'Hem';

  @override
  String get search => 'Sök';

  @override
  String get explore => 'Utforska';

  @override
  String get exploreAnime => 'Utforska anime';

  @override
  String get library => 'Bibliotek';

  @override
  String get settings => 'Inställningar';

  @override
  String get extensions => 'Tillägg';

  @override
  String get retry => 'Försök igen';

  @override
  String get factoryReset => 'Nollställ allt';

  @override
  String get startupError => 'Startfel';

  @override
  String get general => 'Allmänt';

  @override
  String get recordWatchHistory => 'Spara tittarhistorik';

  @override
  String get fullScreenMode => 'Helskärm';

  @override
  String get defaultHomeScreen => 'Standardhemskärm';

  @override
  String get player => 'Spelare';

  @override
  String get defaultPlayer => 'Standardspelare';

  @override
  String get leftGesture => 'Vänster gest';

  @override
  String get rightGesture => 'Höger gest';

  @override
  String get doubleTapToSeek => 'Dubbelklicka för att spola';

  @override
  String get swipeToSeek => 'Svep för att spola';

  @override
  String get seekDuration => 'Spolningstid';

  @override
  String get defaultResizeMode => 'Standardvisningsläge';

  @override
  String get hardwareDecoding => 'Hårdvaruavkodning';

  @override
  String get network => 'Nätverk';

  @override
  String get dnsOverHttps => 'DNS över HTTPS';

  @override
  String get dohProvider => 'DoH-leverantör';

  @override
  String get githubProxy => 'GitHub-proxy';

  @override
  String get githubProxySubtitle =>
      'Dirigera hämtningar av tillägg via jsDelivr för att kringgå operatörsblockeringar.';

  @override
  String get manageExtensions => 'Hantera tillägg';

  @override
  String get resetDataKeepExtensions => 'Återställ data (behåll tillägg)';

  @override
  String get developer => 'Utvecklare';

  @override
  String get developerOptions => 'Utvecklaralternativ';

  @override
  String get about => 'Om appen';

  @override
  String get version => 'Version';

  @override
  String get openSourceLicences => 'Licenser för öppen källkod';

  @override
  String get openSourceLicencesSubtitle =>
      'SkyStream är fri programvara under GNU GPL v3';

  @override
  String get appLegalese =>
      'Copyright © 2025–2026 SkyStreams bidragsgivare.\nSkyStream är fri programvara: du får sprida och ändra den enligt villkoren i GNU General Public License, version 3. Den levereras HELT UTAN GARANTI. Källkoden finns på github.com/akashdh11/skystream.';

  @override
  String get enabled => 'Aktiverad';

  @override
  String get disabled => 'Inaktiverad';

  @override
  String get discord => 'Discord';

  @override
  String get discordSubtitle => 'Gå med i vår server';

  @override
  String get telegram => 'Telegram';

  @override
  String get telegramSubtitle => 'Gå med i vår kanal';

  @override
  String developedBy(String name) {
    return 'Utvecklad av $name';
  }

  @override
  String get system => 'System';

  @override
  String get dark => 'Mörkt';

  @override
  String get light => 'Ljust';

  @override
  String get later => 'Senare';

  @override
  String get updateNow => 'Uppdatera nu';

  @override
  String get save => 'Spara';

  @override
  String get cancel => 'Avbryt';

  @override
  String get close => 'Stäng';

  @override
  String get delete => 'Radera';

  @override
  String get viewDetails => 'Visa detaljer';

  @override
  String get clearAll => 'Rensa allt';

  @override
  String get all => 'Alla';

  @override
  String get none => 'Ingen';

  @override
  String get confirmDownload => 'Bekräfta nedladdning';

  @override
  String get downloadNow => 'Ladda ner nu';

  @override
  String get downloadUnavailable => 'Ej tillgänglig';

  @override
  String get selectAnotherSource => 'Välj en annan';

  @override
  String get watchHistoryCleared => 'Tittarhistorik rensad';

  @override
  String get downloadingUpdate => 'Laddar ner uppdatering…';

  @override
  String updateAvailableTag(String tag) {
    return 'Uppdatering tillgänglig: $tag';
  }

  @override
  String get selectProviderToStart => 'Välj en leverantör för att börja titta';

  @override
  String get continueWatching => 'Fortsätt titta';

  @override
  String get noInternetConnection => 'Ingen internetanslutning';

  @override
  String get goToDownloads => 'Gå till nedladdningar';

  @override
  String get selectProvider => 'Välj leverantör';

  @override
  String get searchHint => 'Sök filmer, serier…';

  @override
  String get recentSearches => 'Senaste sökningar';

  @override
  String removeFromSearchHistory(String query) {
    return 'Ta bort ”$query” från sökhistoriken';
  }

  @override
  String get noResultsFound => 'Inga resultat hittades.';

  @override
  String get popularMovies => 'Populära filmer';

  @override
  String get popularTVShows => 'Populära serier';

  @override
  String get newMovies => 'Nya filmer';

  @override
  String get newTVShows => 'Nya serier';

  @override
  String get featuredMovies => 'Utvalda filmer';

  @override
  String get featuredTVShows => 'Utvalda serier';

  @override
  String get downloads => 'Nedladdningar';

  @override
  String get bookmarks => 'Bokmärken';

  @override
  String get noDownloadsYet => 'Inga nedladdningar ännu';

  @override
  String get deleteAll => 'Radera alla';

  @override
  String get completed => 'Klar';

  @override
  String get statusFinished => 'Klar';

  @override
  String get statusFailed => 'Misslyckades';

  @override
  String get statusCanceled => 'Avbruten';

  @override
  String get statusPaused => 'Pausad';

  @override
  String get language => 'Språk';

  @override
  String get english => 'Engelska';

  @override
  String get hindi => 'Hindi';

  @override
  String get kannada => 'Kannada';

  @override
  String get unknown => 'Okänt';

  @override
  String get on => 'På';

  @override
  String get off => 'Av';

  @override
  String get resetDataSubtitle =>
      'Rensa inställningar, bokmärken och historik, behåll tillägg';

  @override
  String get factoryResetSubtitle =>
      'Radera all data, inställningar och tillägg';

  @override
  String get developerOptionsSubtitle =>
      'Felsökningsverktyg och lokal uppspelning';

  @override
  String get loading => 'Laddar…';

  @override
  String get sec => 'sek';

  @override
  String get min => 'min';

  @override
  String playerRewindSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Bakåt $count sekunder',
      one: 'Bakåt 1 sekund',
    );
    return '$_temp0';
  }

  @override
  String playerForwardSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Framåt $count sekunder',
      one: 'Framåt 1 sekund',
    );
    return '$_temp0';
  }

  @override
  String get builtInPlayer => 'Inbyggd spelare';

  @override
  String get customNotSet => 'Anpassad (inte inställd)';

  @override
  String get left => 'vänster';

  @override
  String get right => 'höger';

  @override
  String size(int size) {
    return 'Storlek: $size';
  }

  @override
  String get background => 'Bakgrund';

  @override
  String get customDohUrlLabel => 'Anpassad DoH-URL';

  @override
  String get enterCustomDohUrl => 'Ange din egen DoH-URL';

  @override
  String get resetDataDialogTitle => 'Återställa data?';

  @override
  String get resetDataDialogContent =>
      'Detta rensar inställningar, bokmärken och historik. Dina installerade tillägg raderas INTE.';

  @override
  String get factoryResetDialogTitle => 'Nollställa allt?';

  @override
  String get factoryResetDialogContent =>
      'Detta raderar ALLT: bokmärken, historik, inställningar och ALLA tillägg. Det går inte att ångra.';

  @override
  String get synopsis => 'Sammanfattning';

  @override
  String get noDescription => 'Ingen beskrivning tillgänglig.';

  @override
  String get videoAlreadyDownloadedPrompt =>
      'Denna video har redan laddats ner. Vad vill du göra?';

  @override
  String get playNow => 'Spela nu';

  @override
  String get upNext => 'Nästa';

  @override
  String get no => 'Nej';

  @override
  String get downloadPaused => 'Nedladdning pausad';

  @override
  String get downloading => 'Laddar ner';

  @override
  String get speed => 'Hastighet';

  @override
  String get remaining => 'Återstår';

  @override
  String get resume => 'Fortsätt';

  @override
  String get pause => 'Pausa';

  @override
  String get subtitles => 'Undertexter';

  @override
  String get options => 'Alternativ';

  @override
  String get noSubtitlesFound => 'Inga undertextspår hittades';

  @override
  String get playbackSpeed => 'Uppspelningshastighet';

  @override
  String get resetDelay => 'Återställ fördröjning';

  @override
  String get resetToDefault => 'Återställ till standard';

  @override
  String get fontSize => 'Textstorlek';

  @override
  String get textColor => 'Textfärg';

  @override
  String get backgroundColor => 'Bakgrundsfärg';

  @override
  String get searchSubtitleNameHint => 'Sök undertextnamn…';

  @override
  String removeRepoConfirm(String repoName) {
    return 'Ta bort $repoName?';
  }

  @override
  String get addRepository => 'Lägg till tilläggskälla';

  @override
  String get installed => 'Installerad';

  @override
  String get repositories => 'Tilläggskällor';

  @override
  String get install => 'Installera';

  @override
  String installFromThisRepositoryTitle(String pluginName) {
    return 'Installera $pluginName från den här tilläggskällan?';
  }

  @override
  String installFromThisRepositoryMessage(
    String source,
    String version,
    String repoName,
  ) {
    return 'Kopian du har kom från $source. Detta installerar version $version från $repoName i stället, och därefter kommer uppdateringarna bara från $repoName.';
  }

  @override
  String get error => 'Fel';

  @override
  String get ok => 'OK';

  @override
  String get movies => 'Filmer';

  @override
  String get series => 'Serier';

  @override
  String get anime => 'Anime';

  @override
  String get liveStreams => 'Live-tv';

  @override
  String get debug => 'DEBUG';

  @override
  String get startOver => 'Börja om';

  @override
  String get goBack => 'Gå tillbaka';

  @override
  String get restartApp => 'Starta om appen';

  @override
  String get resolving => 'Löser länkar…';

  @override
  String get downloaded => 'Nedladdad';

  @override
  String get download => 'Ladda ner';

  @override
  String get streamUrl => 'Stream-URL';

  @override
  String get play => 'Spela';

  @override
  String pausedAt(String time) {
    return 'Pausad vid $time';
  }

  @override
  String get confirmClearHistory => 'Radera all historik?';

  @override
  String seasonWithNumber(Object number) {
    return 'Säsong $number';
  }

  @override
  String get starting => 'Startar…';

  @override
  String percentWatched(int percent) {
    return '$percent% tittat';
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
  String get debugTools => 'Felsökningsverktyg';

  @override
  String get playLocalVideo => 'Lokal video';

  @override
  String get playLocalVideoSubtitle => 'Spela fil från enhet';

  @override
  String get streamUrlSubtitle => 'Spela från nätverks-URL';

  @override
  String get streamTorrent => 'Strömma torrent';

  @override
  String get streamTorrentSubtitle => 'Välj lokal torrent-fil';

  @override
  String get enterVideoUrlHint => 'Ange video-URL (http, magnet etc.)';

  @override
  String get networkStream => 'Nätverksström';

  @override
  String removedFromHistory(String title) {
    return 'Tog bort från historik: $title';
  }

  @override
  String get custom => 'Anpassad';

  @override
  String get removeFromHistory => 'Ta bort från historik';

  @override
  String get live => 'LIVE';

  @override
  String get volume => 'Volym';

  @override
  String get decrease => 'Minska';

  @override
  String get increase => 'Öka';

  @override
  String get brightness => 'Ljusstyrka';

  @override
  String get fit => 'Passa';

  @override
  String get zoom => 'Zooma';

  @override
  String get stretch => 'Sträck ut';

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
    return 'Källa för $playerName';
  }

  @override
  String get goToExtensions => 'Gå till tillägg';

  @override
  String get availableSources => 'Tillgängliga källor';

  @override
  String get seasons => 'Säsonger';

  @override
  String get episodes => 'Avsnitt';

  @override
  String get selectSourceToPlay =>
      'Välj en källa under ”Tillgängliga källor” för att spela.';

  @override
  String episodeCountOnly(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString avsnitt',
      one: '1 avsnitt',
    );
    return '$_temp0';
  }

  @override
  String get noEpisodesFound => 'Inga avsnitt hittades';

  @override
  String get local => 'Lokal';

  @override
  String get remote => 'Fjärr';

  @override
  String get torrent => 'Torrent';

  @override
  String get unlock => 'Lås upp';

  @override
  String get lock => 'Lås';

  @override
  String get sources => 'Källor';

  @override
  String get tracks => 'Spår';

  @override
  String get content => 'Innehåll';

  @override
  String get stats => 'Statistik';

  @override
  String get resize => 'Storlek';

  @override
  String get next => 'Nästa';

  @override
  String get previous => 'Föregående';

  @override
  String get pip => 'PiP';

  @override
  String get rotate => 'Rotera';

  @override
  String get windowed => 'Fönster';

  @override
  String get fullscreen => 'Helskärm';

  @override
  String get movieDetails => 'Filminformation';

  @override
  String get showDetails => 'Serieinformation';

  @override
  String get tagline => 'Slogan';

  @override
  String get status => 'Status';

  @override
  String get releaseDate => 'Utgivningsdatum';

  @override
  String get firstAirDate => 'Sändes första gången';

  @override
  String get originalLanguage => 'Originalspråk';

  @override
  String get originCountry => 'Ursprungsland';

  @override
  String get budgetLabel => 'Budget';

  @override
  String get revenueLabel => 'Intäkt';

  @override
  String get paused => 'Pausad';

  @override
  String get watched => 'Sett';

  @override
  String get watching => 'Tittar';

  @override
  String get lastWatched => 'Senast sedda';

  @override
  String get movie => 'Film';

  @override
  String get director => 'Regissör';

  @override
  String get creator => 'Skapare';

  @override
  String get showMore => 'Läs mer';

  @override
  String get showLess => 'Visa mindre';

  @override
  String get viewAll => 'Visa alla';

  @override
  String get serverError => 'Serverfel.';

  @override
  String get generalError => 'Ett fel uppstod.';

  @override
  String get skip => 'Hoppa över';

  @override
  String get skipIntro => 'Hoppa över intro';

  @override
  String get skipOutro => 'Hoppa över eftertexter';

  @override
  String get skipRecap => 'Hoppa över sammanfattning';

  @override
  String get goLive => 'Gå live';

  @override
  String get dismiss => 'Stäng';

  @override
  String get trying => 'Försöker';

  @override
  String get failed => 'Misslyckades';

  @override
  String get selected => 'Vald';

  @override
  String get playing => 'Spelar';

  @override
  String get pending => 'Väntar';

  @override
  String get openSubtitles => 'OpenSubtitles';

  @override
  String get subDl => 'SubDL';

  @override
  String get subSource => 'SubSource';

  @override
  String get unmeteredQualityPreference =>
      'Kvalitetsinställning för wifi och kabel';

  @override
  String get mobileQualityPreference => 'Kvalitetsinställning för mobilnät';

  @override
  String get anyNoPreference => 'Inget val';

  @override
  String get accounts => 'Konton';

  @override
  String get connectionFailed => 'Anslutning misslyckades';

  @override
  String get username => 'Användarnamn';

  @override
  String get password => 'Lösenord';

  @override
  String get apiKey => 'API-nyckel';

  @override
  String get email => 'E-post';

  @override
  String get openSubtitlesAuthSubtitle =>
      'Ange dina inloggningsuppgifter för högre gränser och undertexter utan reklam.';

  @override
  String get subDlAuthSubtitle =>
      'Ange din API-nyckel för SubDL direkt, eller hämta den med dina inloggningsuppgifter nedan.';

  @override
  String get subSourceAuthSubtitle =>
      'SubSource fungerar direkt, men du kan lägga till en egen officiell API-nyckel i stället för den förvalda, för bättre tillförlitlighet.';

  @override
  String get qualityNotGuaranteed =>
      'Kvaliteten garanteras inte. Källorna sorteras efter den här inställningen, och en källa med flera kvaliteter spelas i den valda eller i närmast lägre. Uppspelningen beror på vad leverantören faktiskt erbjuder.';

  @override
  String get keepSourcesOriginalOrder =>
      'Behåll källornas ursprungliga ordning';

  @override
  String get openLink => 'Öppna länk';

  @override
  String get diagnostics => 'Diagnostik';

  @override
  String get viewLogs => 'Visa loggar';

  @override
  String get viewLogsSubtitle => 'Visa appaktivitet och fel';

  @override
  String get clearCache => 'Rensa bild- och videocache';

  @override
  String get clearCacheSubtitle =>
      'Frigör utrymme som används av cachade bilder och videor';

  @override
  String get clearCacheDialogTitle => 'Rensa cachen?';

  @override
  String get clearCacheDialogContent =>
      'Cachade bilder och videofiler raderas. Dina nedladdningar och inställningar, din historik och dina tillägg blir kvar.';

  @override
  String get clearCacheNow => 'Rensa cachen';

  @override
  String get cacheCleared => 'Cachen är rensad';

  @override
  String get calculating => 'Beräknar…';

  @override
  String get playerControls => 'Spelarkontroller';

  @override
  String get playerControlsSubtitle => 'Visa eller dölj spelarens knappar';

  @override
  String get showPip => 'Bild-i-bild-knapp';

  @override
  String get showResize => 'Storleksknapp';

  @override
  String get showRotate => 'Rotationsknapp';

  @override
  String get showPlaybackSpeed => 'Knapp för uppspelningshastighet';

  @override
  String get showVolume => 'Volymknapp';

  @override
  String get showEpisodeNavigation =>
      'Knappar för föregående och nästa avsnitt';

  @override
  String get playerNothingToPlay => 'Det finns inget att spela.';

  @override
  String playerCouldNotLoadSources(String error) {
    return 'Kunde inte ladda källor: $error';
  }

  @override
  String get playerResolutionCancelled => 'Avbrutet.';

  @override
  String get playerNoStreamsFound => 'Inga källor hittades.';

  @override
  String get playerDrmWidevine =>
      'Den här källan använder Widevine-DRM, som kräver en licensmodul som spelaren inte har.';

  @override
  String get playerDrmPlayReady =>
      'Den här källan använder PlayReady-DRM, som kräver en licensmodul som spelaren inte har.';

  @override
  String get playerDrmLicenceServer =>
      'Den här källan behöver en dekrypteringsnyckel från en licensserver, men servern gav ingen användbar nyckel.';

  @override
  String get playerDrmUnknown =>
      'Den här källan är krypterad, och ingen användbar dekrypteringsnyckel följde med.';

  @override
  String playerPlaybackFailed(String error) {
    return 'Uppspelningen misslyckades: $error';
  }

  @override
  String playerNoSourcesPlayable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Ingen av de $count källorna gick att spela.',
      one: 'Den enda källan gick inte att spela.',
    );
    return '$_temp0';
  }

  @override
  String playerNoSourcesPlayableWithReason(int count, String reason) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Ingen av de $count källorna gick att spela – $reason',
      one: 'Den enda källan gick inte att spela – $reason',
    );
    return '$_temp0';
  }

  @override
  String get playerPreparingTorrent => 'Förbereder torrenten…';

  @override
  String playerTorrentPeers(
    int connected,
    int total,
    String speed,
    String loaded,
  ) {
    return '$connected/$total peers · $speed · $loaded nedladdat';
  }

  @override
  String get playerReasonTorrentNotPrepared =>
      'torrenten kunde inte förberedas';

  @override
  String get playerReasonNoPlayableAddress => 'källan har ingen spelbar adress';

  @override
  String get playerReasonLiveFeedDropped => 'livestreamen bröts gång på gång';

  @override
  String get playerReasonStreamEndedEarly => 'videon tog slut för tidigt';

  @override
  String get playerReasonPlaybackError => 'uppspelningsfel';

  @override
  String get playerReasonSourceStoppedResponding => 'källan slutade svara';

  @override
  String get playerReasonSourceNeverStarted => 'källan startade aldrig';

  @override
  String get playerReasonNetworkDropped => 'nätverksanslutningen bröts';

  @override
  String get playerSourceReachable => 'Nåbar';

  @override
  String get playerReasonStreamEndedBeforePlaying =>
      'videon tog slut innan den hann spelas';

  @override
  String playerFinished(String title) {
    return 'Du har sett klart ”$title”';
  }

  @override
  String get playerReconnecting => 'Återansluter…';

  @override
  String get playerWaitingForNetwork => 'Väntar på nätverk…';

  @override
  String get torrentStats => 'Torrentstatistik';

  @override
  String get original => 'Original';

  @override
  String playerTrackNumber(int id) {
    return 'Spår $id';
  }

  @override
  String get subtitleDelay => 'Undertextfördröjning';

  @override
  String get playerSourceRestoredPrevious =>
      'Den källan gick inte att spela. Den förra är tillbaka.';

  @override
  String get playerTorrentFileNotReady => 'Filen är inte redo att spelas ännu.';

  @override
  String get torrentFiles => 'Torrentfiler';

  @override
  String get audio => 'Ljud';

  @override
  String get noAudioTracksReported => 'Inga ljudspår rapporterades';

  @override
  String get loadSubtitleFile => 'Öppna undertextfil';

  @override
  String get searchSubtitlesOnline => 'Sök online';

  @override
  String get subtitleLanguage => 'Undertextspråk';

  @override
  String subtitleSearchFailed(String error) {
    return 'Sökningen misslyckades: $error';
  }

  @override
  String get subtitleSearchPrompt =>
      'Sök efter en titel för att hitta undertexter till den.';

  @override
  String get noSubtitlesFoundTryAnother =>
      'Inga undertexter hittades. Prova en annan titel eller ett annat språk, eller kontrollera anslutningen.';

  @override
  String get seedsPeers => 'Seedare / Peers';

  @override
  String get subtitleAppearanceNote =>
      'Ändringar syns direkt. Medan en video spelas kan du också ändra stilen under Undertextstil på spelarens flik Undertexter.';

  @override
  String get textSize => 'Textstorlek';

  @override
  String get subtitleTextColour => 'Textfärg';

  @override
  String get resetSubtitleAppearance => 'Återställ undertexternas utseende';

  @override
  String get resetSubtitleAppearanceSubtitle =>
      'Tillbaka till vit text i storlek 22';

  @override
  String get subtitlePreviewSample => 'Bäckasiner söker vila på tuvor';

  @override
  String get colorWhite => 'Vit';

  @override
  String get colorYellow => 'Gul';

  @override
  String get colorCyan => 'Cyan';

  @override
  String get colorGreen => 'Grön';

  @override
  String get colorMagenta => 'Magenta';

  @override
  String get colorRed => 'Röd';

  @override
  String get colorBlack => 'Svart';

  @override
  String get colorDarkGrey => 'Mörkgrå';

  @override
  String get subtitleStyle => 'Undertextstil';

  @override
  String get subtitleBackgroundOpacity => 'Bakgrundens opacitet';

  @override
  String get subtitleOutline => 'Kontur';

  @override
  String get subtitleOutlineNone => 'Ingen';

  @override
  String get subtitleOutlineThin => 'Tunn';

  @override
  String get subtitleOutlineNormal => 'Normal';

  @override
  String get subtitleOutlineThick => 'Tjock';

  @override
  String get subtitlePosition => 'Position';

  @override
  String get subtitlePositionBottom => 'Längst ner';

  @override
  String subtitlePositionRaised(int percent) {
    return '+$percent%';
  }

  @override
  String get subtitleBold => 'Fetstil';

  @override
  String get subtitleFont => 'Typsnitt';

  @override
  String get subtitleFontDefault => 'Standard';

  @override
  String get subtitleFontSerif => 'Seriff';

  @override
  String get subtitleFontMonospace => 'Fast bredd';

  @override
  String get subtitleTextOpacity => 'Textens opacitet';

  @override
  String subtitlePercent(int percent) {
    return '$percent%';
  }

  @override
  String get subtitleEncoding => 'Teckenkodning';

  @override
  String get subtitleEncodingAuto => 'Automatisk';

  @override
  String get subtitleEncodingCentralEuropean => 'Centraleuropeisk';

  @override
  String get subtitleEncodingCyrillic => 'Kyrillisk';

  @override
  String get subtitleEncodingWestern => 'Västeuropeisk';

  @override
  String get subtitleEncodingGreek => 'Grekisk';

  @override
  String get subtitleEncodingTurkish => 'Turkisk';

  @override
  String get subtitleEncodingHebrew => 'Hebreisk';

  @override
  String get subtitleEncodingArabic => 'Arabisk';

  @override
  String get subtitleEncodingBaltic => 'Baltisk';

  @override
  String get subtitleEncodingVietnamese => 'Vietnamesisk';

  @override
  String get stepperDecrease => 'Minska';

  @override
  String get stepperIncrease => 'Öka';

  @override
  String get playerNowPlaying => 'Spelas nu';

  @override
  String get playerQualityFilterDropped =>
      'Inget matchade din kvalitetsinställning, så alla källor visas.';

  @override
  String playerSeeders(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count seedare',
      one: '$count seedare',
    );
    return '$_temp0';
  }

  @override
  String get playerFiles => 'Filer';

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
  String get audioDelay => 'Ljudfördröjning';

  @override
  String get subtitleSearchTitleFallback =>
      'Inget matchade titelns ID. Visar träffar på titelns namn i stället.';

  @override
  String get subtitleSearchSeasonFallback =>
      'Inga undertexter för det här avsnittet. De här gäller hela säsongen, så kontrollera avsnittsnumret i filnamnet.';

  @override
  String get sourcesSearching => 'Söker i scrapers…';

  @override
  String get sourcesEmptyFiltered => 'Inga källor matchar de valda filtren.';

  @override
  String get sourcesEmptyAllFailed =>
      'Alla scrapers misslyckades. Kontrollera anslutningen eller uppdatera dem.';

  @override
  String sourcesEmptySomeFailed(int failed, int total) {
    return 'Inga källor hittades. $failed av $total scrapers misslyckades.';
  }

  @override
  String get sourcesEmptyNothingFound =>
      'Ingen av dina scrapers har den här titeln.';

  @override
  String get subtitleDefault => 'Undertexter som standard';

  @override
  String get subtitleDefaultAuto => 'Automatisk';

  @override
  String get subtitleDefaultAutoDetail =>
      'En video börjar med den undertext som källan väljer, helst på ditt undertextspråk om källan har det.';

  @override
  String get subtitleDefaultOffDetail =>
      'En video börjar utan undertext. Du kan fortfarande slå på en under Undertexter i spelaren.';

  @override
  String get audioLanguage => 'Ljudspråk';

  @override
  String get audioLanguageAuto => 'Automatisk';

  @override
  String get audioLanguageAutoDetail =>
      'En video börjar med det ljud som källan väljer.';

  @override
  String get networkBuffer => 'Nätverksbuffert';

  @override
  String playerGettingLinks(String plugin) {
    return 'Hämtar källor från $plugin…';
  }

  @override
  String get playerSourceChecking => 'Kontrollerar…';

  @override
  String get playerSourceOpening => 'Öppnar…';

  @override
  String get playerSourceNotChecked => 'Inte kontrollerad';

  @override
  String get playerReasonNoAnswer => 'inget svar från länken';

  @override
  String get playerSourceUnplayable => 'Går inte att spela';

  @override
  String get playerSourceCannotSeek => 'Kan inte spolas';

  @override
  String get playerSourceNotVideo => 'Ingen video';

  @override
  String get nuvioPlugins => 'Nuvio-insticksfiler';

  @override
  String get stremioAddons => 'Stremio-add-ons';

  @override
  String get addonSourcesSearchTooltip => 'Sök bland källor';

  @override
  String get addonSourcesCloseSearchTooltip => 'Stäng sökningen';

  @override
  String get addonSourcesSearchHint => 'Add-on, leverantör, kvalitet…';

  @override
  String get cloudStream => 'CloudStream';

  @override
  String get searchTagSkyStream => 'SkyStream';

  @override
  String get searchTagStremio => 'Stremio';

  @override
  String get searchTagNuvio => 'Nuvio';

  @override
  String get cloudStreamExtensions => 'CloudStream-tillägg';

  @override
  String get cloudStreamExtensionsSubtitle =>
      'Installera och hantera CloudStream-tillägg (.cs3)';

  @override
  String get cloudStreamOn =>
      'Leverantörer från installerade tillägg visas på Hem, i sökningen och i listan över leverantörer.';

  @override
  String get cloudStreamOff =>
      'Av: inga CloudStream-tillägg laddas, och deras leverantörer döljs överallt. Inget avinstalleras.';

  @override
  String cloudStreamUpdatesAvailable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count uppdateringar tillgängliga',
      one: '$count uppdatering tillgänglig',
    );
    return '$_temp0';
  }

  @override
  String get cloudStreamRemove => 'Ta bort';

  @override
  String cloudStreamProviders(String names) {
    return 'Leverantörer: $names';
  }

  @override
  String get cloudStreamUpdate => 'Uppdatera';

  @override
  String cloudStreamUninstalled(String name) {
    return '$name har tagits bort';
  }

  @override
  String get clearanceVerify => 'Verifiera';

  @override
  String checksCheckingAll(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Automatisk verifiering hos $count webbplatser…',
      one: 'Automatisk verifiering hos $count webbplats…',
    );
    return '$_temp0';
  }

  @override
  String checksNeedYou(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count webbplatser behöver dig',
      one: '$count webbplats behöver dig',
    );
    return '$_temp0';
  }

  @override
  String checksCleared(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count verifierade',
      one: '$count verifierad',
    );
    return '$_temp0';
  }

  @override
  String checksChecking(int count) {
    return '$count verifieras';
  }

  @override
  String checksFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count kunde inte verifieras',
      one: '$count kunde inte verifieras',
    );
    return '$_temp0';
  }

  @override
  String checksOpening(String site) {
    return 'Öppnar verifieringen för $site…';
  }

  @override
  String get checksVerifyAll => 'Verifiera alla';

  @override
  String get checksShow => 'Visa webbplatserna';

  @override
  String get checksHide => 'Dölj webbplatserna';

  @override
  String get checkStateNeedsYou => 'Behöver en snabb verifiering av dig';

  @override
  String get checkStateCleared => 'Verifierad';

  @override
  String get checkStateSearchingAgain => 'Verifierad · söker igen…';

  @override
  String get checkStateUnreachable => 'Webbplatsen svarar inte';

  @override
  String get checkStateBlocked => 'Blockerad av webbplatsen; prova utan VPN';

  @override
  String checkStateSentElsewhere(String host) {
    return 'Skickar webbläsaren till $host; tillägget kan behöva uppdateras';
  }

  @override
  String get checkStateStillNotCleared => 'Fortfarande inte verifierad';

  @override
  String get checkStateOutdated =>
      'Uppdatera Android System WebView för att klara webbplatsens verifiering';

  @override
  String get checkStateTooOld =>
      'Enhetens webbläsare är för gammal för webbplatsens verifiering';

  @override
  String get checkStateIneffective =>
      'Verifieringen lyckades, men webbplatsen nekar fortfarande SkyStream. Försök igen om några minuter.';

  @override
  String get checkStateKeepsAsking =>
      'Webbplatsen ber om verifiering gång på gång. Försök senare, eller utan VPN.';

  @override
  String get checkUpdateWebView => 'Uppdatera';

  @override
  String get checkAskAgain => 'Fråga igen';

  @override
  String get checkQuietNote => 'Öppnas inte av sig själv';

  @override
  String checkMovedFrom(String site) {
    return 'flyttad från $site';
  }

  @override
  String get checkCloudStreamExtension => 'Ett CloudStream-tillägg';

  @override
  String checkLineChecking(String site, int seconds) {
    return 'Automatisk verifiering hos $site… $seconds s';
  }

  @override
  String checkLineNeedsYou(String site) {
    return '$site kräver en snabb verifiering';
  }

  @override
  String get extensionSheetCantShow =>
      'Den här delen kan inte visas i SkyStream ännu.';

  @override
  String get extensionSheetClose => 'Stäng';

  @override
  String get extensionSheetForceClose => 'Tvinga stängning';

  @override
  String get extensionSheetMore => 'Mer';

  @override
  String extensionSheetError(String error) {
    return 'Tillägget kunde inte göra det: $error';
  }

  @override
  String get extensionSheetFieldHint => 'Skriv här';

  @override
  String get extensionCopied => 'Kopierat';

  @override
  String get extensionOpenLink => 'Öppna länk';

  @override
  String get swipeAgainToBoost => 'Svep uppåt igen för att gå över 100%';

  @override
  String get showStatusOngoing => 'Pågående';

  @override
  String get showStatusCompleted => 'Avslutad';

  @override
  String get comingSoon => 'Kommer snart';

  @override
  String episodeAirsOn(String date) {
    return 'Sänds $date';
  }

  @override
  String seasonNumberAndName(Object number, String name) {
    return 'Säsong $number: $name';
  }

  @override
  String castLine(String names) {
    return 'Medverkande: $names';
  }

  @override
  String get actorRoleMain => 'Huvudroll';

  @override
  String get actorRoleSupporting => 'Biroll';

  @override
  String get actorRoleBackground => 'Statist';

  @override
  String get playerQuality => 'Kvalitet';

  @override
  String get playerQualityAuto => 'Automatisk';

  @override
  String playerQualityAutoPlaying(String height) {
    return 'Automatisk · $height';
  }

  @override
  String get networkBufferAuto => 'Automatisk (rekommenderas)';

  @override
  String get networkBufferAutoHint =>
      'Anpassas för varje video efter dess bithastighet och enhetens minne.';

  @override
  String get devQoeLog => 'QoE-logg';

  @override
  String get devQoeLogSubtitle => 'Skriver uppspelningstider till appens logg';

  @override
  String get playerGoLive => 'Gå till live';

  @override
  String playerBehindLive(String time) {
    return '$time efter live';
  }

  @override
  String devDisplayReadout(int width, int height, String ratio) {
    return 'Skärm: $width × $height dp vid $ratio×';
  }

  @override
  String get windowMinimize => 'Minimera';

  @override
  String get windowMaximize => 'Maximera';

  @override
  String get windowRestore => 'Återställ';

  @override
  String get windowStayOnTop => 'Alltid överst';

  @override
  String get menuWindow => 'Fönster';

  @override
  String get menuStayOnTop => 'Alltid överst';

  @override
  String get menuDisableStayOnTop => 'Stäng av Alltid överst';

  @override
  String get migrationTitle => 'Uppdaterar ditt bibliotek';

  @override
  String get migrationBody =>
      'Detta händer en gång efter en uppdatering. Din historik, dina bokmärken, nedladdningar och inställningar följer med.';

  @override
  String migrationProgress(int step, int steps) {
    return 'Steg $step av $steps';
  }

  @override
  String get migrationStalled =>
      'Uppdateringen av ditt bibliotek blev inte klar de två senaste gångerna.';

  @override
  String get storageNewerTitle =>
      'Det här biblioteket är från en nyare version av SkyStream';

  @override
  String get storageNewerBody =>
      'Installera den senaste versionen av SkyStream för att öppna det. Inget på enheten har ändrats.';

  @override
  String get safeStartNotice =>
      'SkyStream startade utan tillägg efter två misslyckade starter.';

  @override
  String get extensionsOffThisLaunch =>
      'Tilläggen är avstängda den här gången, eftersom appen inte startade som den skulle. De laddas igen nästa gång.';

  @override
  String get checkForUpdates => 'Sök efter uppdateringar';

  @override
  String get addAddon => 'Lägg till add-on';

  @override
  String get switchOn => 'Slå på';

  @override
  String get switchOff => 'Stäng av';

  @override
  String get catalogLastCheckFailed => 'Den senaste kontrollen misslyckades';

  @override
  String get catalogErrorNotARepository => 'Adressen är ingen tilläggskälla';

  @override
  String get catalogErrorUnreachable => 'Svarar inte';

  @override
  String get catalogErrorNeedsPerson =>
      'Webbplatsen kräver verifiering: öppna den och verifiera dig';

  @override
  String get catalogErrorTooLarge => 'Filen är för stor för att laddas';

  @override
  String get catalogErrorBadArchive =>
      'Nedladdningen är ingen användbar insticksfil';

  @override
  String get catalogErrorIncompatible =>
      'Fungerar inte med den här versionen av appen';

  @override
  String get catalogErrorAlreadyAdded => 'Har redan lagts till';

  @override
  String get catalogErrorSystemOff => 'Slå på CloudStream först';

  @override
  String get catalogErrorNotListed => 'Finns inte längre i tilläggskällan';

  @override
  String get catalogErrorNameClash => 'Två scrapers har samma filnamn';

  @override
  String get catalogErrorUnexpected => 'Något gick fel';

  @override
  String get repositoryGeneric => 'Tilläggskälla';

  @override
  String get addonGeneric => 'Add-on';

  @override
  String extensionsNewRepositoriesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count nya tilläggskällor',
      one: '$count ny tilläggskälla',
    );
    return '$_temp0';
  }

  @override
  String get searchNoExtensions => 'Lägg till tillägg för att söka i dem';

  @override
  String get searchSectionLoadFailed => 'Kunde inte laddas';

  @override
  String get extensionFailedTimeout => 'Svaret tog för lång tid';

  @override
  String get extensionFailedCheck => 'Webbplatsen kräver verifiering';

  @override
  String get extensionFailedOffline => 'Kunde inte ansluta';

  @override
  String get extensionCutShort => 'Stoppades innan svaret kom';

  @override
  String get titleMissing =>
      'Titelns tillägg är inte installerat, eller så är det avstängt';

  @override
  String get titleExtensionFailed => 'Titelns tillägg kunde inte laddas';

  @override
  String get titleWaiting => 'Väntar på att titelns tillägg ska laddas';

  @override
  String get titleNotDescribed => 'Ingen add-on kunde beskriva den här titeln';

  @override
  String get noStreamsFound => 'Inga källor hittades';

  @override
  String get checkingDebrid => 'Kontrollerar debrid…';

  @override
  String get titleNeedsTmdbKey => 'Den här titeln kräver en TMDB-nyckel';

  @override
  String get titleTmdbKeyRefused => 'TMDB nekade nyckeln';

  @override
  String get titleNoDetails => 'Det finns ingen information om den här titeln';

  @override
  String get titleNotLinked =>
      'Den här animen är inte länkad till TMDB, så inga källor kan hittas';

  @override
  String get gridEmpty => 'Inget att visa här';

  @override
  String get gridLoadFailed => 'Kunde inte ladda listan';

  @override
  String get gridMoreFailed => 'Kunde inte ladda resten';

  @override
  String get gridUnavailable => 'Listan är inte tillgänglig';

  @override
  String get chooseProvider => 'Välj leverantör';

  @override
  String get homeFirstRunTitle => 'Lägg till en leverantör för att börja titta';

  @override
  String get homeFirstRunBody =>
      'SkyStream har inget eget innehåll. Det kommer från leverantörer, i tilläggskällor som du lägger till.';

  @override
  String get homeStepAddRepository => 'Lägg till en tilläggskälla';

  @override
  String get homeStepInstallProvider => 'Installera en leverantör';

  @override
  String get homeSelectBody =>
      'Välj en leverantör som fyller Hem, eller installera en under Tillägg.';

  @override
  String get homeNothingTitle => 'Inget på Hem';

  @override
  String get homeNothingBody =>
      'Ingen leverantör visas här. Välj en, eller hitta något i Utforska.';

  @override
  String get exploreTitles => 'Utforska titlar';

  @override
  String homeUnavailableTitle(String provider) {
    return '$provider kan inte visas';
  }

  @override
  String get homeUnavailableBody =>
      'Leverantören kan ha tagits bort eller stängts av, eller så gick den inte att ladda. Den är fortfarande vald för Hem.';

  @override
  String homeLoadFailedTitle(String provider) {
    return 'Kunde inte ladda $provider';
  }

  @override
  String get youreOffline => 'Du är offline';

  @override
  String get wifiSignInTitle => 'Det här wifi-nätverket kräver inloggning';

  @override
  String get wifiSignInBody => 'Inget laddas förrän du har loggat in.';

  @override
  String get wifiSignInOpen => 'Logga in på wifi';

  @override
  String get wifiSignInNotOpened =>
      'Kunde inte öppna inloggningssidan. Öppna enhetens wifi-inställningar.';

  @override
  String homeProviderEmpty(String provider) {
    return '$provider har inget att visa';
  }

  @override
  String get homeOfflineSaved => 'Offline · titlar från förra gången';

  @override
  String get homeUpdateFailedSaved =>
      'Kunde inte uppdatera · titlar från förra gången';

  @override
  String get homeOneProviderAtATime => 'Hem visar en leverantör i taget';

  @override
  String get homeShowNothing => 'Visa inget på Hem';

  @override
  String get searchProviders => 'Sök leverantörer';

  @override
  String get addToBookmarks => 'Lägg till i bokmärken';

  @override
  String get removeFromBookmarks => 'Ta bort från bokmärken';

  @override
  String get bookmarkAddFailed => 'Kunde inte lägga till i bokmärken';

  @override
  String get moreOptions => 'Fler alternativ';

  @override
  String get keyHintEnter => 'Enter';

  @override
  String get keyHintDelete => 'Del';

  @override
  String homeSlidePosition(int number, int count) {
    return '$number av $count';
  }

  @override
  String get homePauseSlideshow => 'Pausa bildspelet';

  @override
  String get homePlaySlideshow => 'Spela bildspelet';

  @override
  String get homeMoreInfo => 'Mer information';

  @override
  String get viewDetailsAction => 'Visa detaljer';

  @override
  String get clearWatchHistoryTitle => 'Rensa tittarhistoriken?';

  @override
  String get clearWatchHistoryBody =>
      'Detta tar bort allt du har tittat på från Historik och Fortsätt titta. Bokmärken och nedladdningar blir kvar.';

  @override
  String homeMinutesLeft(int minutes) {
    return '$minutes min kvar';
  }

  @override
  String get homeLiveChannel => 'Livekanal';

  @override
  String get removeFromHistoryAction => 'Ta bort från historik';

  @override
  String get removeFromTraktAction => 'Ta bort från Trakt';

  @override
  String get syncedFromTrakt => 'Synkat från Trakt';

  @override
  String removeFromTraktTitle(String title) {
    return 'Ta bort ”$title” från Trakt?';
  }

  @override
  String get removeFromTraktBody =>
      'Detta tar bort titelns förlopp från ditt Trakt-konto, på alla enheter som synkar med det. Din historik på den här enheten blir kvar.';

  @override
  String get syncedRemoveFailed => 'Kunde inte ta bort från Trakt';

  @override
  String searchResultsFor(String query) {
    return 'Resultat för ”$query”';
  }

  @override
  String get searchScopeAll => 'Alla leverantörer';

  @override
  String searchOnlyProvider(String provider) {
    return 'Bara $provider';
  }

  @override
  String get searchClearQuery => 'Rensa sökfältet';

  @override
  String get searchChipPending => '…';

  @override
  String get searchChipNone => '· inga';

  @override
  String get searchChipFailed => 'fel';

  @override
  String get searchChipFailedRetry => 'fel · Försök igen';

  @override
  String searchChipCutShortRetry(int count) {
    return '$count · Försök igen';
  }

  @override
  String searchChipLabelResults(String provider, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count resultat',
      one: '$count resultat',
    );
    return '$provider, $_temp0';
  }

  @override
  String searchChipLabelSearching(String provider) {
    return '$provider, söker';
  }

  @override
  String searchChipLabelNone(String provider) {
    return '$provider, inget hittades';
  }

  @override
  String searchChipLabelFailed(String provider) {
    return '$provider, kunde inte söka';
  }

  @override
  String searchChipLabelFailedRetry(String provider) {
    return '$provider, kunde inte söka. Försök igen';
  }

  @override
  String searchChipLabelCutShortRetry(String provider, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count resultat',
      one: '$count resultat',
    );
    return '$provider, $_temp0 hittills. Försök igen';
  }

  @override
  String searchSectionResults(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count resultat',
      one: '$count resultat',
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
  String get searchIdleTitle => 'Sök hos dina leverantörer';

  @override
  String searchNoResultsFor(String query) {
    return 'Inga resultat för ”$query”';
  }

  @override
  String get searchAllProviders => 'Sök överallt';

  @override
  String get searchFailedTitle => 'Sökningen fungerade inte';

  @override
  String get searchSuggestions => 'Förslag';

  @override
  String get searchClearRecents => 'Rensa';

  @override
  String get searchClearRecentsTitle => 'Rensa senaste sökningar?';

  @override
  String get searchClearRecentsBody =>
      'De rensas både från Sök och från sökningen i Utforska.';

  @override
  String searchFillSuggestion(String title) {
    return 'Skriv ”$title” i sökfältet';
  }

  @override
  String get clearRecentSearches => 'Rensa senaste sökningar';

  @override
  String get searchBackClears => 'Tillbaka rensar sökningen';

  @override
  String get letterGridSpace => 'Blank';

  @override
  String get letterGridBackspace => 'Backsteg';

  @override
  String get letterGridKeyboard => 'Systemets tangentbord';

  @override
  String get exploreFilters => 'Filter';

  @override
  String exploreFiltersActive(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Filter, $count aktiva',
      one: 'Filter, $count aktivt',
    );
    return '$_temp0';
  }

  @override
  String get exploreGenre => 'Genre';

  @override
  String get exploreYear => 'År';

  @override
  String get exploreRating => 'Betyg';

  @override
  String get exploreTitleLanguage => 'Titelspråk';

  @override
  String get exploreAnyGenre => 'Alla genrer';

  @override
  String get exploreAnyYear => 'Alla år';

  @override
  String get exploreAnyRating => 'Alla betyg';

  @override
  String exploreRatingAtLeast(int rating) {
    return '$rating+ stjärnor';
  }

  @override
  String exploreLanguageChip(String language) {
    return 'Språk: $language';
  }

  @override
  String exploreTitleLanguageChip(String language) {
    return 'Titlar: $language';
  }

  @override
  String get exploreClear => 'Rensa';

  @override
  String get exploreDone => 'Klar';

  @override
  String get exploreRemoveFilter => 'Ta bort filter';

  @override
  String get exploreTitleRomaji => 'Romaji';

  @override
  String get exploreTitleNative => 'Originalskrift';

  @override
  String get exploreTrendingTvShows => 'Trendande serier';

  @override
  String get exploreAiringToday => 'Sänds idag';

  @override
  String get exploreAnimeTrending => 'Trendar just nu';

  @override
  String get exploreAnimeAiredRecently => 'Nystartade';

  @override
  String get exploreAnimeTopSeason => 'Säsongens bästa';

  @override
  String get exploreAnimeBestLastSeason => 'Förra säsongens bästa';

  @override
  String get exploreNeedsTmdbKey => 'För Utforska krävs en TMDB-nyckel';

  @override
  String get exploreNeedsTmdbKeyHint =>
      'Filmer och serier kommer från TMDB. Anime och Stremio kräver ingen nyckel.';

  @override
  String get exploreRowFailed => 'Kunde inte ladda den här raden';

  @override
  String get exploreLoadFailed => 'Kunde inte ladda Utforska';

  @override
  String exploreRated(String score) {
    return '★ $score';
  }

  @override
  String get titleTmdbUnreachable =>
      'TMDB svarar inte, så inga källor kan hittas';

  @override
  String get sourcesCached => 'Cachad';

  @override
  String get sourcesOpensApp => 'Annan app';

  @override
  String get libraryHistory => 'Historik';

  @override
  String get libraryNoDownloadsHint =>
      'Filmer och avsnitt som du laddar ner spelas här, även offline.';

  @override
  String get libraryNoBookmarks => 'Inga bokmärken ännu';

  @override
  String get libraryNoBookmarksHint =>
      'Bokmärk en titel på dess sida så dyker den upp här.';

  @override
  String get libraryNoHistory => 'Inget här ännu';

  @override
  String get libraryNoHistoryHint => 'Det du tittar på dyker upp här.';

  @override
  String get libraryDownloadsFailed => 'Kunde inte visa dina nedladdningar';

  @override
  String get libraryBookmarksFailed => 'Kunde inte visa dina bokmärken';

  @override
  String get libraryHistoryFailed => 'Kunde inte visa din historik';

  @override
  String get bookmark => 'Bokmärke';

  @override
  String get settingsFullScreenLine =>
      'Appen fyller skärmen och spelaren använder sin tv-layout, för en dator som är ansluten till en tv.';

  @override
  String get settingsGeneralLine => 'Språk, startflik, tittarhistorik';

  @override
  String get settingsSystemDefault => 'Systemets standard';

  @override
  String get settingsWatchHistoryOn => 'Används för Fortsätt titta';

  @override
  String get searchChipSiteCheck => 'verifiering';

  @override
  String searchChipLabelSiteCheck(String provider) {
    return '$provider, väntar på verifiering';
  }

  @override
  String get searchCheckStateChecking => 'Verifierar automatiskt…';

  @override
  String get searchCheckStateOpening => 'Öppnar verifieringen…';

  @override
  String get sourcesOpen => 'Öppna';

  @override
  String get sourcesPeerToPeer => 'P2P';

  @override
  String extensionFailedBlocked(String host) {
    return '$host blockerade anslutningen; prova utan VPN';
  }

  @override
  String extensionFailedHttp(String host, String status) {
    return '$host svarade med fel $status';
  }

  @override
  String get extensionNotHandled => 'Hanterar inte den här sortens titel';

  @override
  String sourcesOfSystem(String system) {
    return 'Källor från $system';
  }

  @override
  String get sourcesAsking => 'Söker i add-ons…';

  @override
  String get sourcesSearchingLinks => 'Söker efter källor…';

  @override
  String sourcesFromAddons(int links, int addons) {
    String _temp0 = intl.Intl.pluralLogic(
      links,
      locale: localeName,
      other: '$links källor',
      one: '$links källa',
    );
    String _temp1 = intl.Intl.pluralLogic(
      addons,
      locale: localeName,
      other: '$addons add-ons',
      one: '$addons add-on',
    );
    return '$_temp0 från $_temp1';
  }

  @override
  String sourcesFound(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count källor hittades',
      one: '$count källa hittades',
    );
    return '$_temp0';
  }

  @override
  String sourcesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count källor',
      one: '$count källa',
    );
    return '$_temp0';
  }

  @override
  String sourcesCountUnavailable(int count, int unavailable) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count källor',
      one: '$count källa',
    );
    return '$_temp0, $unavailable fungerar inte';
  }

  @override
  String sourcesWorking(int count) {
    return '$count fungerar';
  }

  @override
  String sourcesWorkingUnavailable(int working, int unavailable) {
    return '$working fungerar, $unavailable fungerar inte';
  }

  @override
  String sourcesUnavailable(int count) {
    return '$count fungerar inte';
  }

  @override
  String get sourcesTopPick => 'Bästa valet';

  @override
  String sourcesReady(int count) {
    return 'Redo att spelas ($count)';
  }

  @override
  String get sourcesTested => 'Testade';

  @override
  String get sourcesDirect => 'Direktlänk';

  @override
  String get sourcesNoneForTitle => 'Inga källor för den här titeln';

  @override
  String get sourcesWaiting => 'Väntar…';

  @override
  String sourcesBlocked(int status) {
    return 'Blockerad ($status)';
  }

  @override
  String sourcesNotFound(int status) {
    return 'Hittades inte ($status)';
  }

  @override
  String get sourcesUnreachable => 'Onåbar';

  @override
  String get sourcesTimedOut => 'Tog för lång tid';

  @override
  String get sourcesClearFilters => 'Rensa filter';

  @override
  String get sourcesEmptyNoneOn =>
      'Ingen add-on eller scraper som hittar källor är på. Lägg till en under Tillägg.';

  @override
  String get sourcesEmptyNoId =>
      'Titeln har inget TMDB-ID eller IMDb-ID, så inga källor kan hittas';

  @override
  String get sourcesEmptyNotHandledAddons =>
      'Ingen av dina add-ons har källor för den här sortens titel.';

  @override
  String get sourcesEmptyNotHandledScrapers =>
      'Ingen av dina scrapers har källor för den här sortens titel.';

  @override
  String get sourcesEmptyNotHandledBoth =>
      'Ingen av dina add-ons eller scrapers har källor för den här sortens titel.';

  @override
  String get sourcesEmptyNothingFoundAddons =>
      'Ingen add-on hittade källor för den här titeln.';

  @override
  String get sourcesEmptyNothingFoundBoth =>
      'Ingen add-on eller scraper hittade källor för den här titeln.';

  @override
  String get sourcesEmptyAllFailedAddons =>
      'Alla add-ons misslyckades. Kontrollera anslutningen eller uppdatera dem.';

  @override
  String get sourcesEmptyAllFailedBoth =>
      'Alla add-ons och scrapers misslyckades. Kontrollera anslutningen eller uppdatera dina tillägg.';

  @override
  String sourcesEmptySomeFailedAddons(int failed, int total) {
    return 'Inga källor hittades. $failed av $total add-ons misslyckades.';
  }

  @override
  String sourcesEmptySomeFailedBoth(int failed, int total) {
    return 'Inga källor hittades. $failed av $total add-ons och scrapers misslyckades.';
  }

  @override
  String get bookmarkRemoved => 'Borttagen från bokmärken';

  @override
  String get libraryUndo => 'Ångra';

  @override
  String get libraryCantOpen => 'Titeln kan inte öppnas härifrån.';

  @override
  String get libraryRemoveFailed => 'Kunde inte ta bort. Försök igen.';

  @override
  String get libraryStillLoading =>
      'Tilläggen laddas fortfarande. Försök igen om en stund.';

  @override
  String get historyTitle => 'Tittarhistorik';

  @override
  String get historyOff => 'Tittarhistoriken är av, så inget nytt läggs till.';

  @override
  String get libraryDownloadQueue => 'Nedladdningskö';

  @override
  String get libraryInProgress => 'Pågående';

  @override
  String libraryCountDownloading(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString laddas ner';
  }

  @override
  String libraryCountQueued(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString i kö';
  }

  @override
  String libraryCountWaiting(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString väntar';
  }

  @override
  String libraryCountPaused(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString pausade',
      one: '$countString pausad',
    );
    return '$_temp0';
  }

  @override
  String libraryCountFailed(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString misslyckades';
  }

  @override
  String libraryCountDone(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString klara',
      one: '$countString klart',
    );
    return '$_temp0';
  }

  @override
  String get libraryStatusQueued => 'I kö';

  @override
  String get libraryStatusStarting => 'Startar';

  @override
  String get libraryStatusWaiting => 'Väntar';

  @override
  String get libraryReasonNoSpace => 'För lite utrymme';

  @override
  String get libraryReasonConnection => 'Anslutningen bröts';

  @override
  String get libraryReasonNoAccess => 'Ingen åtkomst till mappen';

  @override
  String get libraryReasonLink => 'Länken fungerar inte längre';

  @override
  String get libraryReasonNoLink => 'Ingen källa hittades';

  @override
  String get libraryFindsLink => 'Söker en ny länk';

  @override
  String get libraryReasonUnsupported => 'Den här sorten kan inte sparas';

  @override
  String get libraryFileGone =>
      'Filen hittades inte. Den har flyttats eller raderats.';

  @override
  String get libraryFileOutOfReach =>
      'Mappen går inte att nå. Sitter kortet eller disken i?';

  @override
  String libraryEpisodeNamed(String number, String name) {
    return '$number: $name';
  }

  @override
  String get libraryShowEpisodes => 'Visa avsnitt';

  @override
  String get libraryHideEpisodes => 'Dölj avsnitt';

  @override
  String libraryArrived(String received, String total) {
    return '$received / $total';
  }

  @override
  String libraryArrivedAbout(String received, String total) {
    return '$received / ca $total';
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
    return 'Cirka $size';
  }

  @override
  String get settingsGroupPreferences => 'Anpassning';

  @override
  String get settingsGroupApp => 'App';

  @override
  String get settingsSkystreamLine => 'Tilläggskällor och deras tillägg';

  @override
  String get settingsNuvioLine => 'Scrapers som hittar källor';

  @override
  String get settingsStremioLine => 'Kataloger, källor och undertexter';

  @override
  String get settingsAppLine => 'Utvecklaralternativ';

  @override
  String get settingsAboutLine => 'Utvecklare, community, version';

  @override
  String get settingsNotSaved =>
      'Kunde inte spara detta. Det gäller tills du stänger appen.';

  @override
  String get settingsSkystream => 'SkyStream-leverantörer';

  @override
  String get settingsApp => 'Appdata och utvecklare';

  @override
  String sourceNumber(int number) {
    return 'Källa $number';
  }

  @override
  String get librarySelect => 'Välj';

  @override
  String librarySelectedCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString valda',
      one: '$countString vald',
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

    return '$selectedString av $countString valda';
  }

  @override
  String get librarySelectAll => 'Välj alla';

  @override
  String get libraryDeselectAll => 'Välj inga';

  @override
  String get libraryCancelSelection => 'Avbryt valet';

  @override
  String get librarySelectDone => 'Klar';

  @override
  String get libraryDeleteSelected => 'Radera valda';

  @override
  String libraryDeleteCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Radera $countString';
  }

  @override
  String get libraryDeleteOne => 'Radera den här nedladdningen?';

  @override
  String libraryDeleteEpisodes(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Radera $countString avsnitt?',
      one: 'Radera $countString avsnitt?',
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
      other: 'Radera $countString nedladdningar?',
      one: 'Radera $countString nedladdning?',
    );
    return '$_temp0';
  }

  @override
  String libraryDeleteOneBody(String name) {
    return '”$name” raderas från enheten.';
  }

  @override
  String libraryDeleteManyBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'De raderas från enheten.',
      one: 'Den raderas från enheten.',
    );
    return '$_temp0';
  }

  @override
  String libraryDeleteFrees(String size) {
    return 'Det frigör $size.';
  }

  @override
  String libraryDeletePartBody(String name) {
    return 'Den del av ”$name” som har laddats ner raderas.';
  }

  @override
  String libraryDeletePartsBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'De redan nedladdade delarna raderas.',
      one: 'Den redan nedladdade delen raderas.',
    );
    return '$_temp0';
  }

  @override
  String get libraryRemoveQuestion => 'Ta bort från listan?';

  @override
  String libraryRemoveGone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Filerna finns inte längre.',
      one: 'Filen finns inte längre.',
    );
    return '$_temp0';
  }

  @override
  String libraryRemoveOutOfReach(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Filerna går inte att nå just nu, så de ligger kvar.',
      one: 'Filen går inte att nå just nu, så den ligger kvar.',
    );
    return '$_temp0';
  }

  @override
  String libraryRefusedOne(String name) {
    return 'Kunde inte radera ”$name”';
  }

  @override
  String libraryRefusedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Kunde inte radera $count nedladdningar',
      one: 'Kunde inte radera $count nedladdning',
    );
    return '$_temp0';
  }

  @override
  String libraryRefusedBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Filerna ligger kvar. Ta bara bort nedladdningarna från listan?',
      one: 'Filen ligger kvar. Ta bara bort nedladdningen från listan?',
    );
    return '$_temp0';
  }

  @override
  String get libraryKeep => 'Behåll';

  @override
  String libraryStayOutOfReach(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count nedladdningar är kvar i listan. Mapparna går inte att nå just nu.',
      one:
          '$count nedladdning är kvar i listan. Mappen går inte att nå just nu.',
    );
    return '$_temp0';
  }

  @override
  String libraryStayRefused(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count nedladdningar kunde inte raderas och är kvar i listan.',
      one: '$count nedladdning kunde inte raderas och är kvar i listan.',
    );
    return '$_temp0';
  }

  @override
  String get libraryRemoveLater =>
      'Det går inte att ta bort ännu. Försök igen om en stund.';

  @override
  String get libraryDeleted => 'Raderat';

  @override
  String get libraryCancelDownload => 'Avbryt nedladdning';

  @override
  String get libraryCancelQuestion => 'Avbryt den här nedladdningen?';

  @override
  String libraryCancelBody(String size) {
    return '$size som har laddats ner raderas.';
  }

  @override
  String get libraryDownloadFailed => 'Nedladdningen misslyckades';

  @override
  String libraryStartFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Kunde inte starta $count nedladdningar. Försök igen.',
      one: 'Kunde inte starta nedladdningen. Försök igen.',
    );
    return '$_temp0';
  }

  @override
  String get libraryQueuedHint => 'Startar när en annan nedladdning är klar.';

  @override
  String get libraryWaits => 'Fortsätter av sig själv.';

  @override
  String get libraryWaitsNetwork =>
      'Ingen anslutning. Fortsätter av sig själv.';

  @override
  String get libraryWaitsBusy =>
      'Webbplatsen är upptagen. Fortsätter av sig själv.';

  @override
  String get libraryOnlyWhileOpen =>
      'Laddas bara ner medan du har SkyStream öppet.';

  @override
  String get libraryReasonTooLarge =>
      'Den här disken klarar inte filer över 4 GB';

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
    return '$hours tim $minutes min';
  }

  @override
  String libraryTimeMinutes(String minutes) {
    return '$minutes min';
  }

  @override
  String get libraryTimeSoon => 'Mindre än en minut';

  @override
  String get libraryPauseAll => 'Pausa alla';

  @override
  String get libraryResumeAll => 'Fortsätt med alla';

  @override
  String get libraryDownloadAgain => 'Ladda ner igen';

  @override
  String get libraryWaitingNetwork => 'Ingen anslutning';

  @override
  String get libraryWaitingBusy => 'Webbplatsen är upptagen';

  @override
  String libraryTimeLeft(String time) {
    return '$time kvar';
  }

  @override
  String get playerReasonUnsupported =>
      'den här sortens källa kan inte spelas på enheten';

  @override
  String get homePreviousSlide => 'Föregående bild';

  @override
  String get homeNextSlide => 'Nästa bild';

  @override
  String get bookmarkAdded => 'Tillagd i bokmärken';

  @override
  String syncedRemoved(String title) {
    return '”$title” har tagits bort från Trakt';
  }

  @override
  String get exploreSource => 'Källa för Utforska';

  @override
  String get exploreSourceMovies => 'Filmer och serier';

  @override
  String get exploreSourceMoviesFrom => 'Filmer och serier från TMDB';

  @override
  String get exploreSourceAnimeFrom => 'Anime från AniList';

  @override
  String exploreSourceNamed(String source) {
    return 'Källa för Utforska: $source';
  }

  @override
  String get exploreFilterOn => 'filter på';

  @override
  String get searchProvidersNone => 'Ingen leverantör hittades';

  @override
  String get homeRefresh => 'Läs in igen';

  @override
  String get exploreHeroFailed => 'Kunde inte ladda titlarna';

  @override
  String get exploreNothingMatches => 'Inget matchar filtren';

  @override
  String get exploreNothingHere => 'Inget här just nu';

  @override
  String get settingsGroupAccounts => 'Konton och nätverk';

  @override
  String get settingsLinkElsewhere =>
      'Öppna den här adressen på mobilen eller datorn';

  @override
  String get settingsLinkNotOpened => 'Kunde inte öppna adressen';

  @override
  String libraryEpisodeVoice(String episode, String voice) {
    return '$episode ($voice)';
  }

  @override
  String titleEpisodeNumber(int number) {
    return 'Avsnitt $number';
  }

  @override
  String get titleEpisodeNoName => 'Avsnitt';

  @override
  String titleEpisodesInRange(String range) {
    return 'Avsnitt $range';
  }

  @override
  String titleSpokenRating(String score) {
    return 'Betyg $score';
  }

  @override
  String titleSpokenMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count minuter',
      one: '$count minut',
    );
    return '$_temp0';
  }

  @override
  String titleSpokenMinutesLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count minuter kvar',
      one: '$count minut kvar',
    );
    return '$_temp0';
  }

  @override
  String titlePlayerNotInstalled(String player) {
    return 'Spelaren $player är inte installerad, så den inbyggda spelaren användes.';
  }

  @override
  String titlePlayerFailed(String player) {
    return '$player kunde inte öppna detta, så den inbyggda spelaren användes.';
  }

  @override
  String titlePlayerMayFail(String player) {
    return '$player kanske inte kan spela den här källan.';
  }

  @override
  String get sourcesRefresh => 'Läs in igen';

  @override
  String get sourcesDetails => 'Detaljer';

  @override
  String get sourcesDetailsHide => 'Dölj';

  @override
  String sourcesStatusAddons(int count) {
    return 'Status för add-ons · $count';
  }

  @override
  String sourcesStatusScrapers(int count) {
    return 'Nuvio-scrapers · $count';
  }

  @override
  String sourcesStatusBoth(int count) {
    return 'Add-ons och scrapers · $count';
  }

  @override
  String sourcesTriedIds(String ids) {
    return 'Provade ID:n: $ids';
  }

  @override
  String get sourcesCopy => 'Kopiera';

  @override
  String get sourcesCopied => 'Diagnostik kopierad';

  @override
  String get sourcesWhy => 'Varför?';

  @override
  String get sourcesNoLink => 'Den här källan har ingen användbar länk.';

  @override
  String sourcesOpenFailed(String name) {
    return 'Kunde inte öppna $name.';
  }

  @override
  String get seasonSpecials => 'Specialavsnitt';

  @override
  String get libraryNoticeRunning => 'Laddar ner';

  @override
  String get libraryNoticeFinished => 'Nedladdning klar';

  @override
  String get libraryNoticeStopped =>
      'Stoppades. Öppna SkyStream för att fortsätta.';

  @override
  String playerNameAndState(String name, String state) {
    return '$name: $state';
  }

  @override
  String get watchParty => 'Watchparty';

  @override
  String get partyStart => 'Starta ett watchparty';

  @override
  String get partyAbout =>
      'Alla tittar via sina egna tillägg. Ni är alltid på samma ställe och delar pauser och chatt.';

  @override
  String get partyCode => 'Kod för att gå med';

  @override
  String get partyShare => 'Dela';

  @override
  String partyInvitation(String title, String code) {
    return 'Titta på ”$title” med mig i SkyStream. Öppna Inställningar, välj ”Gå med via kod” och skriv $code.';
  }

  @override
  String get partyHere => 'Här nu';

  @override
  String get partyInvite => 'Bjud in';

  @override
  String get partyChat => 'Chatt';

  @override
  String partyYou(String name) {
    return '$name (du)';
  }

  @override
  String get partyGuest => 'Gäst';

  @override
  String get partyHost => 'Värd';

  @override
  String get partyReady => 'Redo';

  @override
  String get partyLooking => 'Söker en källa';

  @override
  String get partyNoSource => 'Ingen källa hittades';

  @override
  String get partyAway => 'Borta en stund';

  @override
  String get partyTogether => 'Starta tillsammans';

  @override
  String get partyHostStarts => 'Värden startar filmen.';

  @override
  String get partyComeBack => 'Tillbaka till filmen';

  @override
  String get partyMissing =>
      'Inget av dina tillägg har filmen. Välj en källa själv, så tittar du tillsammans med de andra.';

  @override
  String get partyByHand =>
      'Välj en källa, så tittar du tillsammans med de andra.';

  @override
  String get partyEveryone => 'Alla får pausa';

  @override
  String get partyLeave => 'Lämna watchpartyt';

  @override
  String get partyName => 'Ditt namn';

  @override
  String get partyJoin => 'Gå med via kod';

  @override
  String get partyJoinLine =>
      'Titta tillsammans med någon som har startat ett watchparty';

  @override
  String get partyJoinNow => 'Gå med';

  @override
  String get partyCodeWrong => 'En kod består av åtta bokstäver och siffror.';

  @override
  String get partyConnecting => 'Ansluter…';

  @override
  String get partyAgain => 'Återansluter…';

  @override
  String get partyNotThere =>
      'Inget watchparty har den här koden. Det kanske redan är slut.';

  @override
  String get partyFull => 'Det här watchpartyt är fullt.';

  @override
  String get partyTooMany => 'För många försök. Försök igen om en timme.';

  @override
  String get partyClosed =>
      'Det går inte att ha watchparty just nu. Försök igen senare.';

  @override
  String get partyOffline =>
      'Kan inte nå watchpartyt. Kontrollera anslutningen.';

  @override
  String get partyOver => 'Watchpartyt är slut.';

  @override
  String get partyMessage => 'Meddelande';

  @override
  String get partySend => 'Skicka';

  @override
  String get partyNoMessages => 'Inga meddelanden än';

  @override
  String partyPaused(String name) {
    return '$name pausade för alla';
  }

  @override
  String get partyYouPaused => 'Du pausade för alla';

  @override
  String partyWaitingFor(String name) {
    return 'Väntar på $name';
  }

  @override
  String partyWaitingForMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Väntar på $count personer',
      one: 'Väntar på en person',
    );
    return '$_temp0';
  }

  @override
  String partyPeople(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count personer är här',
      one: 'En person är här',
    );
    return '$_temp0';
  }

  @override
  String get partyOnlyHostPauses => 'Bara värden kan pausa';

  @override
  String get partyOnlyHostJumps => 'Bara värden kan spola framåt eller bakåt';

  @override
  String get partyOnlyHostPicks => 'Bara värden kan välja vad som spelas';

  @override
  String get partyGoesOn => 'Du är fortfarande med i watchpartyt.';

  @override
  String partySwitch(String title) {
    return 'Byt till ”$title”';
  }

  @override
  String get partyNoSwitch => 'Det går inte att välja en annan film just nu.';

  @override
  String playerOptionsSubtitles(String track) {
    return 'Alternativ, undertexter: $track';
  }

  @override
  String get playerSeekBar => 'Tidslinje';

  @override
  String playerSpokenHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count timmar',
      one: '$count timme',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count minuter',
      one: '$count minut',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sekunder',
      one: '$count sekund',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenPlace(String time, String length) {
    return '$time av $length';
  }

  @override
  String get playerShowControls => 'Visa kontroller';

  @override
  String get playerNextEpisode => 'Nästa avsnitt';

  @override
  String playerNextEpisodeIn(int count) {
    return 'Nästa avsnitt om $count s';
  }

  @override
  String playerNextStartsAfter(int count) {
    return 'Startar av sig självt om $count sekunder';
  }

  @override
  String playerNextSkips(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Hoppar över $count filleravsnitt',
      one: 'Hoppar över $count filleravsnitt',
    );
    return '$_temp0';
  }

  @override
  String get settingsNotSavedUndone => 'Kunde inte spara detta.';

  @override
  String get settingsPlayerLine => 'Gester, uppspelning, kvalitet, knappar';

  @override
  String get settingsPlayerGestures => 'Pekgester';

  @override
  String get settingsPlayerPlayback => 'Uppspelning';

  @override
  String get settingsPlayerControls => 'Kontroller';

  @override
  String get settingsMaximumVolume => 'Högsta volym';

  @override
  String settingsVolumeLouder(int percent) {
    return '$percent% · högre än originalet';
  }

  @override
  String settingsVolumeNoBoost(int percent) {
    return '$percent% · ingen förstärkning';
  }

  @override
  String get settingsMaximumVolumeHelp =>
      'Över 100% gör spelaren ljudet starkare än det spelades in. Tysta filmer hörs bättre, men högljudda kan låta förvrängda.';

  @override
  String get settingsQualityFilter => 'Kvalitetsfilter';

  @override
  String get settingsQualityFilterAll => 'Visa alla (sortera bara)';

  @override
  String get settingsQualityFilterAllLine =>
      'Källorna sorteras efter din kvalitetsinställning, men inga döljs.';

  @override
  String get settingsQualityFilterHideBelow => 'Dölj källor med lägre kvalitet';

  @override
  String get settingsQualityFilterHideBelowLine =>
      'Bara källor med din valda kvalitet eller högre visas. Om inga uppfyller det visas alla.';

  @override
  String get settingsQualityFilterHideAbove => 'Dölj källor med högre kvalitet';

  @override
  String get settingsQualityFilterHideAboveLine =>
      'Bara källor med din valda kvalitet eller lägre visas (sparar data). Om inga uppfyller det visas alla.';

  @override
  String get settingsQualityFilterNote =>
      'Kvalitetsinställningen (wifi/mobilnät) avgör vilken nivå filtret utgår från.';

  @override
  String get settingsSubtitlesLine => 'Standard, storlek, färg, position';

  @override
  String get settingsSubtitlesAppearance => 'Utseende';

  @override
  String get settingsSubtitlesPreview => 'Förhandsvisning av undertexter';

  @override
  String get settingsNetworkLine => 'DNS över HTTPS, GitHub-proxy';

  @override
  String get settingsDnsLine =>
      'Slår upp webbplatsers adresser via en krypterad anslutning, i hela appen och dess tillägg.';

  @override
  String settingsDnsSilent(String service) {
    return '$service · svarar inte, så enhetens DNS används';
  }

  @override
  String get settingsDnsAddressNeeded =>
      'Ange en adress som börjar med https://';

  @override
  String settingsDnsNoAnswer(String host) {
    return '$host svarar inte.';
  }

  @override
  String settingsDnsNotDns(String host) {
    return '$host svarar, men inte som en server för DNS över HTTPS.';
  }

  @override
  String settingsDnsRefused(String host) {
    return '$host vägrar svara den här appen.';
  }

  @override
  String settingsDnsBlocksAds(String host) {
    return '$host · blockerar reklam';
  }

  @override
  String get settingsSaveAnyway => 'Spara ändå';

  @override
  String get libraryFolder => 'Plats för nedladdningar';

  @override
  String get libraryFolderUsual => 'Enhetens nedladdningsmapp';

  @override
  String get libraryFolderOther => 'En annan mapp';

  @override
  String get libraryFolderOtherHint =>
      'På ett kort, en disk eller någon annanstans';

  @override
  String get libraryFolderNote =>
      'Videorna sparas där i en mapp som heter Skystream. Det du redan har laddat ner ligger kvar.';

  @override
  String get libraryFolderTrying => 'Kontrollerar om appen kan spara där…';

  @override
  String get libraryFolderFull => 'Mappen har inget utrymme kvar.';

  @override
  String get libraryFolderNotAllowed =>
      'Appen får inte spara där. Du kan ändra det i enhetens inställningar.';

  @override
  String get libraryFolderUnwritable =>
      'Appen kan inte spara i den mappen. Välj en annan.';

  @override
  String get libraryFolderGone =>
      'Mappen går inte att nå. Sitter disken eller kortet i?';

  @override
  String get libraryFolderNoWindow =>
      'Det går inte att välja mapp på den här enheten.';

  @override
  String get libraryParallel => 'Samtidiga nedladdningar';

  @override
  String libraryParallelCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count i taget',
      one: 'En i taget',
    );
    return '$_temp0';
  }

  @override
  String get libraryConnections => 'Anslutningar per nedladdning';

  @override
  String libraryConnectionsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count anslutningar',
      one: 'En anslutning',
    );
    return '$_temp0';
  }

  @override
  String get libraryConnectionsNote =>
      'Fler anslutningar kan gå snabbare. Vissa webbplatser tillåter bara en.';

  @override
  String get searchMoviesAndShows => 'Filmer och serier';

  @override
  String searchIn(String what) {
    return 'Sök i: $what';
  }

  @override
  String searchStatusProviders(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count leverantörer',
      one: '$count leverantör',
    );
    return '$_temp0';
  }

  @override
  String searchStatusAnswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count har svarat',
      one: '$count har svarat',
    );
    return '$_temp0';
  }

  @override
  String searchStatusAllAnswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'alla har svarat',
      one: 'har svarat',
    );
    return '$_temp0';
  }

  @override
  String searchStatusFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count misslyckades',
      one: '$count misslyckades',
    );
    return '$_temp0';
  }

  @override
  String searchStatusSiteChecks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count verifieringar',
      one: '$count verifiering',
    );
    return '$_temp0';
  }

  @override
  String get searchOneSearching => 'Söker…';

  @override
  String get searchOneSiteCheck => 'Väntar på verifiering';

  @override
  String searchOneSoFar(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count resultat',
      one: '$count resultat',
    );
    return '$_temp0 hittills';
  }

  @override
  String get gridAddonGone =>
      'Den här add-onen är av eller inte längre installerad';

  @override
  String get gridManageAddons => 'Hantera add-ons';

  @override
  String get exploreSourceStremioFrom => 'Kataloger från dina add-ons';

  @override
  String get exploreStremio => 'Utforska Stremio';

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
      other: '$count kataloger',
      one: '$count katalog',
    );
    return '$_temp0';
  }

  @override
  String get exploreNoStreams =>
      'Ingen av dina add-ons har källor ännu. Installera en som har det för att kunna spela något.';

  @override
  String get exploreNoAddons => 'Inga add-ons ännu';

  @override
  String get exploreNoAddonsHint =>
      'Installera Cinemeta för kataloger, och sedan en add-on som har källor.';

  @override
  String get exploreNoCatalogs => 'Inga kataloger att bläddra i';

  @override
  String get exploreNoCatalogsHint =>
      'Ingen av dina add-ons har någon. Det har Cinemeta.';

  @override
  String get exploreCatalogsEmpty => 'Dina kataloger är tomma just nu';

  @override
  String get exploreSearchNone => 'Inga resultat hittades';

  @override
  String get exploreSearchNoneHint =>
      'Prova en annan titel, eller kontrollera stavningen.';

  @override
  String homeCheckRunning(String site) {
    return 'Automatisk verifiering hos $site…';
  }

  @override
  String get playerPlaysFromStartOnly =>
      'Det går inte att spola i den här källan. Den spelas bara från början.';

  @override
  String get playerMinuteMissing => 'Ungefär en minut av videon saknas.';

  @override
  String get playerSubtitlesNotLoaded => 'Undertexterna kunde inte laddas.';

  @override
  String get playerAudioNotPlayable => 'Ljudspåret går inte att spela.';

  @override
  String get playerReasonUndecodable =>
      'enheten kan inte spela det här videoformatet';

  @override
  String get settingsDefaultPlayerNote =>
      'En annan spelare måste redan vara installerad. Det du tittar på där läggs inte till i din historik.';

  @override
  String get settingsLinkQrCode => 'QR-kod för adressen';

  @override
  String get accountSubtitleServices => 'Undertexttjänster';

  @override
  String get accountBuiltIn => 'Fungerar utan konto';

  @override
  String get accountOwnKey => 'Din egen API-nyckel';

  @override
  String get accountKeySaved => 'API-nyckel sparad';

  @override
  String get accountNotSet => 'Inte inställd';

  @override
  String accountSignedInAs(String name) {
    return 'Inloggad som $name';
  }

  @override
  String accountSetUp(String service) {
    return '$service är redo att användas.';
  }

  @override
  String get accountKeyOptional => 'API-nyckel (valfri)';

  @override
  String get accountKeyNeeded => 'Ange din API-nyckel.';

  @override
  String get accountBothOrNeither =>
      'Fyll i både namn och lösenord, eller inget av dem.';

  @override
  String get accountShowPassword => 'Visa lösenord';

  @override
  String get accountCreate => 'Skapa konto';

  @override
  String get accountGetKey => 'Hämta din nyckel';

  @override
  String get accountSubDlFetch =>
      'Eller logga in så hämtas nyckeln. Ditt lösenord sparas inte.';

  @override
  String accountKeyUnknown(String service) {
    return '$service känner inte igen nyckeln. Kopiera den igen från ditt konto.';
  }

  @override
  String accountSignInRefused(String service) {
    return '$service godtar inte namnet eller lösenordet.';
  }

  @override
  String accountWithoutKey(String service) {
    return 'Ditt konto hos $service har ingen nyckel ännu. Skapa en på webbplatsen.';
  }

  @override
  String accountNoAnswer(String service) {
    return '$service svarar inte. Kontrollera anslutningen.';
  }

  @override
  String accountPause(String service) {
    return '$service ber om en paus. Försök igen senare.';
  }

  @override
  String accountPauseMinutes(String service, int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: '$service ber om en paus. Försök igen om $minutes minuter.',
      one: '$service ber om en paus. Försök igen om en minut.',
    );
    return '$_temp0';
  }

  @override
  String accountBlocked(String service) {
    return '$service svarade med en webbsida i stället för data. Ditt nätverk eller en botverifiering kan vara i vägen. Prova ett annat nätverk.';
  }

  @override
  String accountBlockedTryDns(String service) {
    return '$service svarade med en webbsida i stället för data. Ditt nätverk eller en botverifiering kan vara i vägen. Prova ett annat nätverk, eller slå på DNS över HTTPS under Inställningar › Nätverk.';
  }

  @override
  String accountUnreadable(String service) {
    return '$service gav ett svar som SkyStream inte förstår.';
  }

  @override
  String get accountUnprotected =>
      'Datorns skyddade lagring tar inte emot SkyStreams inloggningsuppgifter. De sparas i appens egen inställningsfil, där andra program kan läsa dem.';

  @override
  String get settingsIntegrations => 'Integrationer och metadata';

  @override
  String get settingsIntegrationsLine =>
      'TMDB-nyckel, knappar för att hoppa över';

  @override
  String get settingsMetadata => 'Metadata';

  @override
  String get settingsSkipping => 'Knappar för att hoppa över';

  @override
  String get settingsAnimeSkip => 'AnimeSkip';

  @override
  String get settingsAnimeSkipLine =>
      'Hittar intron och eftertexter i anime · Beta';

  @override
  String get settingsIntroDb => 'IntroDB';

  @override
  String get settingsIntroDbLine => 'Hittar intron i serier · Beta';

  @override
  String get accountTmdbKey => 'API-nyckel för TMDB';

  @override
  String get accountTmdbNuvio => 'Använder Nuvios nyckel';

  @override
  String get accountTmdbMissing =>
      'Inte inställd. Behövs för Utforska och affischer.';

  @override
  String get accountTmdbHelp =>
      'Filmer och serier i Utforska, affischer och beskrivningar kommer från TMDB. En egen nyckel är gratis.';

  @override
  String get accountTmdbLongToken =>
      'Det här är TMDB:s långa åtkomsttoken. Kopiera den kortare API-nyckeln i stället.';

  @override
  String get accountTmdbEnter => 'Ange en TMDB-nyckel';

  @override
  String get accountNuvioTmdbKey => 'Ta bort Nuvios TMDB-nyckel';

  @override
  String get accountNuvioTmdbKeyLine =>
      'Sparades tidigare för Nuvios insticksfiler';

  @override
  String get accountNuvioTmdbRemove => 'Ta bort Nuvios TMDB-nyckel?';

  @override
  String get accountNuvioTmdbRemoveBody =>
      'Nuvios insticksfiler använder då samma nyckel som resten av appen.';

  @override
  String accountSignInEnded(String service) {
    return 'Inloggningen hos $service har upphört.';
  }

  @override
  String get accountSignInAgain =>
      'Logga in igen under Inställningar › Konton.';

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
  String get accountSectionLine => 'Undertexter, trackers, Debrid och mer';

  @override
  String get accountConnected => 'Kopplad';

  @override
  String get accountNotConnected => 'Inte kopplad';

  @override
  String get accountEnded => 'Inloggningen har upphört. Logga in igen.';

  @override
  String get accountStuck =>
      'SkyStream kan inte läsa inloggningsuppgifterna. Försök igen, eller logga in på nytt.';

  @override
  String get accountStuckKeyring =>
      'SkyStream kan inte läsa inloggningsuppgifterna. Lås upp din nyckelring, eller logga in på nytt.';

  @override
  String accountConnect(String service) {
    return 'Koppla $service';
  }

  @override
  String accountCodeHelpOpen(String service) {
    return 'Öppna sidan för $service och ge SkyStream åtkomst där. Koden är redan ifylld.';
  }

  @override
  String get accountCodeHelpScan => 'Eller skanna QR-koden med mobilen.';

  @override
  String get accountCodeHelpTv =>
      'Skanna QR-koden med mobilen, eller gå till adressen på valfri enhet och skriv in koden. Ge sedan SkyStream åtkomst där.';

  @override
  String accountCodeOpen(String site) {
    return 'Öppna $site';
  }

  @override
  String get accountCodeCopy => 'Kopiera kod';

  @override
  String get accountCodeAsking => 'Hämtar en kod…';

  @override
  String accountCodeWaiting(String service) {
    return 'Väntar på $service…';
  }

  @override
  String accountCodeTrying(String service) {
    return '$service svarar inte. Försöker igen…';
  }

  @override
  String accountCodeNoBrowser(String address) {
    return 'Ingen webbläsare öppnades. Gå till $address på valfri enhet och skriv in koden.';
  }

  @override
  String get accountCodeExpired => 'Koden har gått ut.';

  @override
  String get accountCodeNew => 'Hämta en ny kod';

  @override
  String accountDeclined(String service) {
    return 'Du tackade nej hos $service.';
  }

  @override
  String accountReadOnly(String service) {
    return '$service gav bara rätt att läsa, så inget kunde skickas. Tillåt SkyStream att skriva också.';
  }

  @override
  String accountWrongApp(String service) {
    return '$service godtar inte den här versionen av SkyStream. En uppdatering kan hjälpa.';
  }

  @override
  String get accountNotKept =>
      'Enheten kunde inte spara inloggningsuppgifterna, så du är inte inloggad.';

  @override
  String get accountNoOwnBrowser =>
      'SkyStreams egen webbläsare kan inte starta.';

  @override
  String get accountNoOwnBrowserWindows =>
      'SkyStreams egen webbläsare kan inte starta. I Windows 10 kräver den Microsofts WebView2 Runtime.';

  @override
  String accountNotConnectedTitle(String service) {
    return 'Kunde inte koppla $service';
  }

  @override
  String accountIsConnected(String service) {
    return '$service har kopplats.';
  }

  @override
  String get accountDisconnect => 'Koppla från';

  @override
  String accountDisconnectAsk(String service) {
    return 'Koppla från $service?';
  }

  @override
  String accountDisconnectBody(String service) {
    return 'Det du har tittat på finns kvar hos $service.';
  }

  @override
  String accountDisconnectWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count visningar har inte skickats ännu och går förlorade.',
      one: 'En visning har inte skickats ännu och går förlorad.',
    );
    return '$_temp0';
  }

  @override
  String accountEndedTitle(String service) {
    return 'Inloggningen hos $service har upphört';
  }

  @override
  String accountStuckTitle(String service) {
    return 'SkyStream kan inte läsa inloggningsuppgifterna för $service';
  }

  @override
  String accountRenewBody(String service) {
    return 'Logga in igen för att fortsätta synka det du tittar på. Om du kopplar från finns det du har tittat på kvar hos $service.';
  }

  @override
  String accountRenewWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count visningar har inte skickats ännu. Om du kopplar från går de förlorade.',
      one: 'En visning har inte skickats ännu. Om du kopplar från går den förlorad.',
    );
    return '$_temp0';
  }

  @override
  String get accountRenew => 'Logga in igen';

  @override
  String get playerTooHeavy => 'Videon är för tung för den här enheten.';

  @override
  String playerTooHeavyLighter(String options, String tab) {
    return 'Videon är för tung för den här enheten. Lättare: $options › $tab';
  }

  @override
  String get playerReasonNotSafe =>
      'anslutningen är inte säker, kontrollera enhetens datum och tid';

  @override
  String get playerReasonLinkGone => 'länken fungerar inte längre';

  @override
  String get playerPanelSourceSoftware => 'Mjukvaruavkodning';

  @override
  String get playerPanelSourceChecked => 'Klarade en verifiering';

  @override
  String get playerPanelAudioUnread => 'Ljudspåren kunde inte läsas';

  @override
  String get playerPanelAudioDelayKept => 'Sparas för den här titeln';

  @override
  String get playerPanelTrackForced => 'Tvingad';

  @override
  String get playerPanelTrackSdh => 'SDH';

  @override
  String get playerPanelTrackCommentary => 'Kommentarspår';

  @override
  String get playerPanelSubtitleFailed => 'Kunde inte laddas · Försök igen';

  @override
  String get playerPanelSubtitleUnread => 'Undertexterna kunde inte läsas';

  @override
  String get playerPanelSubtitleNoEpisode => 'Avsnittet finns inte i filen';

  @override
  String get playerPanelSubtitleNoPicker =>
      'Enheten har ingen app att välja filer med';

  @override
  String get playerPanelSubtitleSecond => 'Extra undertext';

  @override
  String get playerSearchAllLanguages => 'Alla språk';

  @override
  String get playerStyleStyled => 'Formaterade undertexter';

  @override
  String get playerStyleAsMade => 'Som de är';

  @override
  String get playerStyleMine => 'Min stil';

  @override
  String get playerStatsEngine => 'Motor';

  @override
  String get playerStatsPicture => 'Bild';

  @override
  String get playerStatsVideo => 'Video';

  @override
  String get playerStatsHardware => 'hårdvara';

  @override
  String get playerStatsSoftware => 'mjukvara';

  @override
  String get playerStatsBuffer => 'Buffert';

  @override
  String get playerStatsDropped => 'Tappade bildrutor';

  @override
  String get playerStatsRow => 'Uppspelningsstatistik';

  @override
  String get playerStatsRowLine =>
      'Visar avkodare, bithastighet, buffert och tappade bildrutor ovanpå filmen';

  @override
  String get playerSeekPicturesRow => 'Bilder på tidslinjen';

  @override
  String get playerSubtitleLanguageAuto =>
      'Appens språk, eller engelska om det inte finns';

  @override
  String playerStartupTrying(String source) {
    return 'Provar $source';
  }

  @override
  String get playerStartupChecking => 'Kontrollerar källorna…';

  @override
  String get playerStartupHeld => 'Välj en källa';

  @override
  String get playerStartupChooseFile => 'Välj en fil';

  @override
  String playerStartupFiles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count filer',
      one: '$count fil',
    );
    return '$_temp0';
  }

  @override
  String get playerStartupTryAgain => 'Försök igen';

  @override
  String get playerStartupElsewhere => 'Öppna i en annan spelare';

  @override
  String playerStartupElsewhereIn(String player) {
    return 'Öppna i $player';
  }

  @override
  String playerStartupElsewhereLost(String player, String headers) {
    return '$player kan inte skicka $headers, som den här källan kan behöva.';
  }

  @override
  String playerStartupElsewhereOver(String player) {
    return '$player börjar från början.';
  }

  @override
  String playerStartupElsewhereMissing(String player) {
    return '$player finns inte på den här enheten.';
  }

  @override
  String playerStartupElsewhereFailed(String player) {
    return '$player öppnade inte länken.';
  }

  @override
  String get nuvioSearchForStreams => 'Sök efter källor';

  @override
  String get stremioSearchAddons => 'Sök i Stremio-add-ons';

  @override
  String sourcesDebridSending(String service) {
    return 'Skickar magnetlänk till $service…';
  }

  @override
  String get sourcesDebridReading => 'Läser torrentens innehåll…';

  @override
  String sourcesDebridPreparing(String service) {
    return '$service: förbereder…';
  }

  @override
  String sourcesDebridFetching(String service, int percent) {
    return '$service: laddar ner $percent%';
  }

  @override
  String get sourcesDebridUnlocking => 'Låser upp direktlänk…';

  @override
  String get titleForgetFailed => 'Kunde inte ta bort titeln från historiken';

  @override
  String get titleStillLoading =>
      'Laddar fortfarande. Den här tar längre tid än vanligt.';

  @override
  String get titleOpening => 'Öppnar…';

  @override
  String get titleBookmarked => 'Bokmärkt';

  @override
  String get titleNameCopied => 'Kopierat till urklipp';

  @override
  String titleRuntimeShort(int count) {
    return '$count min';
  }

  @override
  String titleRuntimeHours(int hours) {
    return '$hours tim';
  }

  @override
  String titleRuntimeLong(int hours, int minutes) {
    return '$hours tim $minutes min';
  }

  @override
  String titleEpisodeOfSeason(int number, int season) {
    return 'Avsnitt $number i säsong $season';
  }

  @override
  String get titleNextEpisode => 'Nästa avsnitt';

  @override
  String titleAirsIn(String episode) {
    return '$episode har premiär om';
  }

  @override
  String get titleAiringNow => 'Sänds nu';

  @override
  String titleDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days dagar',
      one: '$days dag',
    );
    return '$_temp0';
  }

  @override
  String titleHours(int hours) {
    return '$hours tim';
  }

  @override
  String get titleSortAscending => 'Sortera avsnitt, stigande';

  @override
  String get titleSortDescending => 'Sortera avsnitt, fallande';

  @override
  String titleSpokenRange(int from, int to) {
    return 'Avsnitt $from till $to';
  }

  @override
  String titleChangeRange(String episodes) {
    return '$episodes, välj andra';
  }

  @override
  String titlePlaySpecial(String label, int episode) {
    return '$label specialavsnitt $episode';
  }

  @override
  String titleSpecialNumber(int episode) {
    return 'Specialavsnitt $episode';
  }

  @override
  String get titleMarkWatched => 'Markera som sett';

  @override
  String get titleMarkUnwatched => 'Markera som osett';

  @override
  String get titleMarkUpTo => 'Markera detta och tidigare som sedda';

  @override
  String titleMarkedWatched(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString avsnitt markerade som sedda',
      one: '$countString avsnitt markerat som sett',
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
      other: '$countString avsnitt markerade som osedda',
      one: '$countString avsnitt markerat som osett',
    );
    return '$_temp0';
  }

  @override
  String titleUndoMarks(String what) {
    return 'Ångra: $what';
  }

  @override
  String titleUndoIsAbove(String what) {
    return '$what. Ångra finns ovanför avsnitten.';
  }

  @override
  String get titleMarksUndone => 'Ångrat';

  @override
  String get titleUndoFailed => 'Kunde inte ångra. Försök igen.';

  @override
  String titleMarkNoSeason(String season) {
    return 'Kunde inte ladda $season. Inget markerades.';
  }

  @override
  String get titleMarksNotSaved => 'Kunde inte spara. Inget markerades.';

  @override
  String titleLoadingSeason(String season) {
    return 'Laddar $season…';
  }

  @override
  String get titleSelectEpisodes => 'Välj flera avsnitt';

  @override
  String get titleSelectThis => 'Välj';

  @override
  String titleSelectedCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString valda',
      one: '$countString valt',
    );
    return '$_temp0';
  }

  @override
  String get titleSelectAll => 'Välj alla';

  @override
  String titleSelectWhole(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Alla $countString';
  }

  @override
  String get titleSelectSeasons => 'Alla säsonger';

  @override
  String get titleStopSelecting => 'Sluta välja';

  @override
  String get titleUnwatched => 'Osett';

  @override
  String titleSelectNoSeason(String season) {
    return 'Kunde inte ladda $season. Inget mer valdes.';
  }

  @override
  String get titleFiller => 'Filler';

  @override
  String get titleRecap => 'Återblick';

  @override
  String get titleSkipFiller => 'Hoppa över filleravsnitt';

  @override
  String get titleSkipFillerLine => 'Filler och återblickar';

  @override
  String get titleCast => 'Medverkande';

  @override
  String titleCastVoice(String name) {
    return 'Röst: $name';
  }

  @override
  String get titleTrailers => 'Trailrar och extramaterial';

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
      other: '$asked leverantörer',
      one: '$asked leverantör',
    );
    return '$having av $_temp0';
  }

  @override
  String titleSourcesSearched(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Sökte hos $count leverantörer',
      one: 'Sökte hos $count leverantör',
    );
    return '$_temp0';
  }

  @override
  String titleSourcesUnanswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count leverantörer svarade inte',
      one: '$count leverantör svarade inte',
    );
    return '$_temp0';
  }

  @override
  String get titleSourcesSearching => 'Söker hos dina leverantörer';

  @override
  String get titleMoreLikeThis => 'Mer som detta';

  @override
  String get nuvioChooseEpisode => 'Välj ett avsnitt';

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
    return 'Sök i add-ons: S$season E$episode';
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
      other: '$count källor',
      one: '$count källa',
    );
    return '$_temp0, $others kan inte sparas';
  }

  @override
  String get titleTorrentsStay =>
      'Torrenter spelas i den inbyggda spelaren på den här enheten.';

  @override
  String titleTorrentRefused(String player) {
    return 'Systemet lät inte SkyStream köras bakom $player, så detta öppnades i den inbyggda spelaren.';
  }

  @override
  String titleTorrentUnclear(String player) {
    return 'Torrenten har flera videor och $player kan inte fråga vilken, så den öppnades i den inbyggda spelaren.';
  }

  @override
  String get sourcesByHand => 'Sök manuellt';

  @override
  String get sourcesByHandHelp =>
      'Skriv en titel eller ett TMDB-ID. Bara Nuvio-scrapers söker igen.';

  @override
  String get sourcesByHandField => 'Titel eller TMDB-ID';

  @override
  String get sourcesByHandNeedsKey =>
      'Utan en TMDB-nyckel fungerar bara ett ID, till exempel tmdb:603.';

  @override
  String get sourcesByHandImdbNeedsKey =>
      'Ett IMDb-ID kräver en TMDB-nyckel. Ett TMDB-ID fungerar utan.';

  @override
  String get sourcesByHandIsFilm =>
      'Adressen gäller en film, och det här är en serie.';

  @override
  String get sourcesByHandIsSeries =>
      'Adressen gäller en serie, och det här är en film.';

  @override
  String get sourcesByHandFailed => 'TMDB svarar inte. Ett ID fungerar ändå.';

  @override
  String sourcesByHandId(String id) {
    return 'TMDB-ID $id';
  }

  @override
  String get sourcesByHandReset => 'Återställ';

  @override
  String sourcesSearchingFor(String title) {
    return 'Söker: $title';
  }

  @override
  String get titleFindStreams => 'Visa källor';

  @override
  String get titleDirectLinks => 'Fler källor';

  @override
  String get titleDirectFromScrapers =>
      'Källor som hittats via TMDB-ID, de bästa först.';

  @override
  String get titleDirectFromAddons => 'Från dina add-ons, de bästa först.';

  @override
  String get titleDirectFromBoth =>
      'Från dina add-ons och scrapers, de bästa först.';

  @override
  String get titleStreamsFromAddons => 'Källor från dina aktiverade add-ons';

  @override
  String get titleNoAddonHasIt =>
      'Ingen av dina add-ons har källor för den här titeln.';

  @override
  String get titleNoDirectNotLinked =>
      'Den här animen är inte länkad till TMDB, så inga fler källor kan hittas.';

  @override
  String get titleNoDirectNeedsKey =>
      'Appen har ingen TMDB-nyckel, så inga fler källor kan hittas.';

  @override
  String get titleNoDirectKeyRefused =>
      'TMDB nekade nyckeln, så inga fler källor kan hittas.';

  @override
  String get titleNoDirectUnreachable =>
      'TMDB svarar inte, så inga fler källor kan hittas.';

  @override
  String get titleDetailRelease => 'Utgivning';

  @override
  String get titleDetailAwards => 'Utmärkelser';

  @override
  String get titleDetailAddon => 'Add-on';

  @override
  String get titleDetailImdbId => 'IMDb-ID';

  @override
  String get titleStatusRumored => 'Ryktas';

  @override
  String get titleStatusPlanned => 'Planerad';

  @override
  String get titleStatusInProduction => 'I produktion';

  @override
  String get titleStatusPostProduction => 'Efterarbete';

  @override
  String get titleStatusReleased => 'Utgiven';

  @override
  String get titleStatusReturning => 'Fortsätter';

  @override
  String get titleStatusEnded => 'Avslutad';

  @override
  String get titleStatusPilot => 'Pilotavsnitt';

  @override
  String get titleStatusNotReleased => 'Har inte släppts ännu';

  @override
  String get titleStatusOnHiatus => 'Gör uppehåll';

  @override
  String titleCreditDirector(String names) {
    return 'Regissör: $names';
  }

  @override
  String titleCreditCreator(String names) {
    return 'Skapare: $names';
  }

  @override
  String titleCreditWriter(String names) {
    return 'Manus: $names';
  }

  @override
  String titleNamesAndOthers(String names, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$names och $count till',
    );
    return '$_temp0';
  }

  @override
  String get downloadIsQueued => 'Nedladdningen är i kö';

  @override
  String get downloadIsStarting => 'Nedladdningen startar';

  @override
  String downloadIsRunning(String percent) {
    return 'Laddar ner $percent';
  }

  @override
  String get downloadIsPaused => 'Nedladdningen är pausad';

  @override
  String get downloadIsWaiting => 'Nedladdningen väntar';

  @override
  String downloadPercentSpoken(int percent) {
    final intl.NumberFormat percentNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String percentString = percentNumberFormat.format(percent);

    return '$percentString procent';
  }

  @override
  String get titleDetailWriter => 'Manus';

  @override
  String get titleProduction => 'Produktion';

  @override
  String titleTagline(String tagline) {
    return '”$tagline”';
  }

  @override
  String get titleSelectSource => 'Välj källa';

  @override
  String get titleDownloadChecking => 'Kontrollerar…';

  @override
  String get titleDownloadSizeUnknown => 'Okänd storlek';

  @override
  String get titleDownloadToUsual => 'Sparas i din nedladdningsmapp';

  @override
  String titleDownloadToFolder(String folder) {
    return 'Sparas i $folder';
  }

  @override
  String get titleDownloadToApp => 'Sparas bland SkyStreams egna filer';

  @override
  String get titleDownloadNone => 'Ingen av de här källorna kan sparas.';

  @override
  String get titleDownloadBegun => 'Nedladdningen har startat';

  @override
  String titleDownloadMore(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Sedan $countString avsnitt till, vart och ett från en liknande källa',
      one: 'Sedan $countString avsnitt till, från en liknande källa',
    );
    return '$_temp0';
  }

  @override
  String titleDownloadFirstOf(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Första av $countString';
  }

  @override
  String titleDownloadsBegun(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Laddar ner $countString avsnitt',
      one: 'Laddar ner $countString avsnitt',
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

    return 'Bara $countString av $totalString avsnitt kunde läggas till bland dina nedladdningar.';
  }

  @override
  String get titleDownloadOpenSettings => 'Enhetsinställningar';

  @override
  String get titleNoEpisodesNotLinked =>
      'Den här animen är inte länkad till TMDB, så avsnitten kan inte listas.';

  @override
  String get titleNoEpisodesNeedsKey =>
      'Appen har ingen TMDB-nyckel, så avsnitten kan inte listas.';

  @override
  String get titleNoEpisodesKeyRefused =>
      'TMDB nekade nyckeln, så avsnitten kan inte listas.';

  @override
  String get titleNoEpisodesUnreachable =>
      'TMDB svarar inte, så avsnitten kan inte listas.';

  @override
  String get titleCopyOutOfReach =>
      'Den nedladdade kopian går inte att nå. Sitter kortet eller disken i?';

  @override
  String get titleSelectEpisode => 'Välj avsnitt';

  @override
  String get playerReasonLinkNotRenewed =>
      'länken har gått ut och kunde inte förnyas';

  @override
  String get extFilesMissing => 'Filerna saknas';

  @override
  String get extFaultEmpty => 'Ange en adress eller en kod';

  @override
  String get extFaultEmptyAddress => 'Ange en adress';

  @override
  String get extFaultBadAddress => 'Det är varken en webbadress eller en kod';

  @override
  String get extFaultNoAddress => 'Det är ingen webbadress';

  @override
  String get extFaultUnknownCode =>
      'Ingen tilläggskälla har den koden. Kontrollera hur den skrivs.';

  @override
  String get extFaultCodeServiceBusy =>
      'Tjänsten som känner till koderna är upptagen. Försök igen om en minut, eller ange tilläggskällans egen adress.';

  @override
  String extFaultWebPage(String what) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'Adressen visar en webbsida. Adressen till själva add-onen leder till en fil, ofta manifest.json.',
      'other': 'Adressen visar en webbsida. Adressen till själva tilläggskällan leder till en fil, ofta med .json på slutet.',
    });
    return '$_temp0';
  }

  @override
  String extFaultNotARepository(String what) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'Det finns en fil på adressen, men det är ingen add-on',
      'other': 'Det finns en fil på adressen, men det är ingen tilläggskälla',
    });
    return '$_temp0';
  }

  @override
  String get extFaultBroken =>
      'Filen är skadad och kan inte läsas. Bara dess ägare kan laga den.';

  @override
  String get extFaultChangedKind =>
      'Adressen innehåller något annat än förut. Ta bort den och lägg sedan till den igen.';

  @override
  String get extFollowAgain =>
      'Adressen har nu en enda tilläggskälla, inte en lista. Sluta följa den och lägg sedan till den igen.';

  @override
  String get extFaultEmptyList => 'Listar inget att installera';

  @override
  String extFaultTooMany(String count) {
    return 'Listar mer än appen kan läsa (högst $count)';
  }

  @override
  String extFaultNoHost(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': 'Kunde inte hitta $host. Kontrollera anslutningen och adressen.',
      'other': 'Kunde inte hitta adressen. Kontrollera den och anslutningen.',
    });
    return '$_temp0';
  }

  @override
  String extFaultNoConnection(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes':
          'Kunde inte ansluta till $host. Kontrollera anslutningen, eller försök senare.',
      'other':
          'Kunde inte ansluta. Kontrollera anslutningen, eller försök senare.',
    });
    return '$_temp0';
  }

  @override
  String extFaultTimeout(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': 'Svaret från $host tar för lång tid. Försök igen senare.',
      'other': 'Svaret tar för lång tid. Försök igen senare.',
    });
    return '$_temp0';
  }

  @override
  String extFaultInsecure(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes':
          'Anslutningen till $host är inte säker. Kontrollera enhetens datum och tid.',
      'other':
          'Anslutningen är inte säker. Kontrollera enhetens datum och tid.',
    });
    return '$_temp0';
  }

  @override
  String extFaultGithubProxy(String reason) {
    return '$reason Om GitHub är blockerat där du är kan du slå på GitHub-proxy.';
  }

  @override
  String get extFaultNotFound => 'Det finns inget på den adressen';

  @override
  String extFaultRefused(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host vägrar svara den här appen',
      'other': 'Vägrar svara den här appen',
    });
    return '$_temp0';
  }

  @override
  String extFaultRateLimited(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host ber om en paus. Försök igen om några minuter.',
      'other': 'Servern ber om en paus. Försök igen om några minuter.',
    });
    return '$_temp0';
  }

  @override
  String extFaultServerError(String known, String host, String number) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host har problem just nu (fel $number). Försök senare.',
      'other': 'Servern har problem just nu (fel $number). Försök senare.',
    });
    return '$_temp0';
  }

  @override
  String extFaultTooLarge(String size) {
    return 'Filen är för stor för att laddas (högst $size)';
  }

  @override
  String get extFaultNoRoom =>
      'Dina tilläggskällor är för stora tillsammans. Ta bort en först.';

  @override
  String get extFaultBadDownload => 'Nedladdningen är skadad';

  @override
  String get extFaultWrongPlugin =>
      'Nedladdningen är ett annat tillägg än det som listades, så det installerades inte';

  @override
  String get extFaultNameClash =>
      'Ett installerat tillägg använder samma mappnamn';

  @override
  String get extFaultReservedName =>
      'Namnet tillhör appen själv, så tillägget kan inte installeras';

  @override
  String get extFaultNoSpace => 'Enheten har inget utrymme kvar';

  @override
  String get extFaultMemory => 'Behöver mer arbetsminne än enheten kan ge';

  @override
  String get extFaultHung =>
      'Slutade svara två gånger. Får ett nytt försök nästa gång appen startar.';

  @override
  String get extFaultLoadFailed => 'Kan inte laddas';

  @override
  String extFaultLoadFailedWhy(String words) {
    return 'Kan inte laddas: $words';
  }

  @override
  String get playerPipRowOn =>
      'En video fortsätter också i ett litet fönster när du lämnar appen';

  @override
  String get playerPictureInPicture => 'Bild-i-bild';

  @override
  String get playerInPictureInPicture => 'Spelas i bild-i-bild';

  @override
  String get playerBringPictureBack => 'Ta tillbaka bilden';

  @override
  String playerSpokenLeft(String time, String length) {
    return '$time kvar av $length';
  }

  @override
  String get playerShowTimeLeft => 'Visa återstående tid';

  @override
  String get playerShowTimePlayed => 'Visa spelad tid';

  @override
  String get playerAutoplayNextTitle => 'Spela nästa avsnitt';

  @override
  String get playerAutoplayNextOn =>
      'Nästa avsnitt startar av sig självt när ett tar slut';

  @override
  String get playerAutoplayNextOff =>
      'Nästa avsnitt föreslås, men startar inte av sig självt';

  @override
  String get settingsSkipFillerLine =>
      'Hoppar över filler och återblickar i anime';

  @override
  String get playerBufferLength => 'Buffertens längd';

  @override
  String playerBufferLengthUpTo(int minutes) {
    return 'Upp till $minutes min';
  }

  @override
  String get playerBufferLengthNote =>
      'En längre buffert klarar en anslutning som kommer och går. Arbetsminnet sätter gränsen: ju bättre bild, desto färre minuter får plats.';

  @override
  String playerBufferLengthUpToHls(int minutes) {
    return 'Upp till $minutes min, HLS-videor upp till 2 min';
  }

  @override
  String get playerDecoder => 'Avkodare';

  @override
  String get playerDecoderAutoLine => 'Det som passar enheten';

  @override
  String get playerDecoderDeviceFirst => 'Enheten först';

  @override
  String get playerDecoderDeviceFirstLine =>
      'Appen avkodar det som enheten inte kan';

  @override
  String get playerDecoderAppFirst => 'Appen först';

  @override
  String get playerDecoderAppFirstLine =>
      'Prova när bilden är trasig. Kräver mer ström';

  @override
  String get playerDecoderDeviceOnly => 'Bara enheten';

  @override
  String get playerDecoderDeviceOnlyLine =>
      'Det som enheten inte kan avkoda spelas inte';

  @override
  String get playerDecoderAppSound => 'Bild från enheten, ljud från appen';

  @override
  String get playerDecoderAppSoundLine =>
      'Prova när ljudet saknas eller hackar';

  @override
  String get playerDecoderDeviceSound =>
      'Bild från enheten, ljud från enheten först';

  @override
  String get playerDecoderDeviceSoundLine =>
      'Appen avkodar bara ljud som enheten inte kan';

  @override
  String get playerDecoderSwitchOn =>
      'Grafikkortet avkodar videor, vilket sparar ström';

  @override
  String get playerDecoderSwitchOff =>
      'Processorn avkodar videor. Det kan hjälpa när bilden är trasig';

  @override
  String get playerNightMode => 'Nattläge';

  @override
  String get playerNightModeLine =>
      'Gör svaga röster starkare och högljudda scener tystare';

  @override
  String get playerNightModeNotHls =>
      'Gör svaga röster starkare och högljudda scener tystare, men inte i HLS-videor';

  @override
  String get playerPassthrough => 'Passthrough för ljud';

  @override
  String get playerPassthroughAutoLine =>
      'Tv:n eller receivern får originalljudet, till exempel Dolby, när den kan spela det';

  @override
  String get playerPassthroughOffLine =>
      'Enheten avkodar ljudet. Prova när du inte hör något';

  @override
  String get playerPassthroughNightMode => 'Används inte medan nattläget är på';

  @override
  String get playerPassthroughAppSound =>
      'Används inte medan appen avkodar ljudet';

  @override
  String get playerAdvanced => 'Avancerat';

  @override
  String get playerToneMapping => 'Tonmappning';

  @override
  String get playerToneMappingNote =>
      'Hur en HDR-video ser ut på en skärm utan HDR. Prova en annan när filmer är för mörka eller för bleka.';

  @override
  String get playerDeinterlace => 'Avflätning';

  @override
  String get playerDeinterlaceNote =>
      'Tar bort de fina linjer som syns i tv-inspelningar när något rör sig.';

  @override
  String get playerBackgroundAudio => 'Fortsätt spela i bakgrunden';

  @override
  String get playerBackgroundAudioLine =>
      'Du hör en video även när du öppnar en annan app eller släcker skärmen';

  @override
  String get settingsCrashNotice => 'SkyStream stängdes oväntat.';

  @override
  String settingsCrashNoticeWay(String settings, String section, String page) {
    return 'Rapport: $settings › $section › $page.';
  }

  @override
  String get settingsCrashNoticeShare => 'Dela rapport';

  @override
  String get settingsCrashNoticeSave => 'Spara rapport…';

  @override
  String get settingsResetAlso =>
      'Nedladdningar och dina inloggningsuppgifter för trackers och debrid blir kvar. Undertextkonton och dina egna API-nycklar tas bort från appen.';

  @override
  String get settingsResetConfirm => 'Återställ';

  @override
  String get settingsResetClearing => 'Rensar…';

  @override
  String get settingsResetDone =>
      'Inställningar, bokmärken och historik har rensats.';

  @override
  String get settingsResetRefused =>
      'Kunde inte återställa. Inget har ändrats.';

  @override
  String get settingsResetNeedsRoom => 'Det kan behövas lite ledigt utrymme.';

  @override
  String get settingsResetPartly => 'Allt gick inte att rensa.';

  @override
  String get settingsResetAgain =>
      'Starta om SkyStream och försök igen. Det kan behövas lite ledigt utrymme.';

  @override
  String get settingsFactoryStays =>
      'Färdiga nedladdningar blir kvar på enheten, men SkyStream listar dem inte längre. SkyStream stängs när det är klart. Öppna appen igen för att börja om från början.';

  @override
  String get settingsFactorySure => 'Jag förstår att detta inte går att ångra';

  @override
  String get settingsFactoryStopped =>
      'Nollställningen stoppades. Oavslutade nedladdningar kan vara borta, men allt annat är som förut. Frigör lite utrymme och försök igen.';

  @override
  String get settingsFactoryDownloads =>
      'Oavslutade nedladdningar kunde inte raderas.';

  @override
  String get settingsFactoryDownloadsOff =>
      'Nedladdningar fungerar igen när du har startat om SkyStream.';

  @override
  String get settingsFactorySignIns =>
      'Dina inloggningsuppgifter kunde inte raderas: systemets nyckelring är låst eller svarar inte.';

  @override
  String get settingsFactoryRest => 'Radera resten';

  @override
  String get settingsFactoryRefused =>
      'Android lät inte SkyStream radera sina data. Det går på Androids egen sida om appen: ”Lagring” och sedan ”Rensa data”.';

  @override
  String get settingsFactoryOpenSettings => 'Öppna Androids appinfo';

  @override
  String get settingsFactoryDone =>
      'Klart. Öppna SkyStream igen för att börja om från början.';

  @override
  String get settingsFactoryUnfinished =>
      'SkyStream kunde inte radera allt ännu. En annan app kan ha en fil öppen.';

  @override
  String get settingsResetOnly => 'Återställ inställningar';

  @override
  String get settingsResetOnlyLine =>
      'Dina inställningar återgår till standard, och inloggningsuppgifter som sparats med dem tas bort. Allt annat blir kvar.';

  @override
  String get settingsSearch => 'Sök i inställningar';

  @override
  String get settingsLogs => 'Loggar';

  @override
  String get settingsLogsNote =>
      'Vad appen har gjort på sistone, det senaste först. En rapport innehåller också detta, tillsammans med de senaste krascherna och vilken enhet det är. Titlar, webbplatser och mappnamn kan finnas med; lösenord och nycklar tas bort.';

  @override
  String get settingsLogsEmpty => 'Inget har loggats ännu.';

  @override
  String get settingsReportSaveAs => 'Spara…';

  @override
  String get settingsReportSave => 'Spara rapport';

  @override
  String get settingsReportSaveLine => 'Som en textfil i Download/Skystream';

  @override
  String settingsReportSaved(String file) {
    return 'Sparad som $file';
  }

  @override
  String get settingsReportFailed => 'Kunde inte skriva rapporten.';

  @override
  String get settingsReportNotAllowed =>
      'SkyStream får inte skriva filer här. Tillåt det i enhetens inställningar.';

  @override
  String settingsLicenceCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count licenser',
      one: '$count licens',
    );
    return '$_temp0';
  }

  @override
  String get settingsPoweredByFlutter => 'Byggd med Flutter';

  @override
  String get settingsLicencesUnread => 'Licenserna kunde inte läsas.';

  @override
  String get settingsStorage => 'Lagring och återställning';

  @override
  String get settingsCacheNotCleared => 'En del av cachen kunde inte rensas.';

  @override
  String updateYouHave(String version) {
    return 'Du har $version';
  }

  @override
  String get updateWhatsNew => 'Nyheter';

  @override
  String get updateHide => 'Dölj';

  @override
  String get updateHideLine =>
      'Tillbaka döljer detta. Nedladdningen fortsätter.';

  @override
  String updateReady(String version) {
    return 'SkyStream $version är redo att installeras.';
  }

  @override
  String updateReadyWay(String settings, String about) {
    return 'Installera via $settings › $about.';
  }

  @override
  String get updateNotAllowed =>
      'SkyStream får inte installera appar ännu. Tillåt det och försök igen.';

  @override
  String get updateNotOpened =>
      'Installationsprogrammet öppnades inte. Försök igen.';

  @override
  String get updateGone => 'Den nedladdade filen är borta. Ladda ner den igen.';

  @override
  String get updateStopped => 'Nedladdningen stoppades. Försök igen.';

  @override
  String get updateNoNetwork =>
      'Uppdateringen kunde inte laddas ner: inget nätverk.';

  @override
  String get updateDamaged => 'Filen kom fram skadad. Försök igen.';

  @override
  String updateNoRoom(String size) {
    return 'Det finns för lite utrymme: uppdateringen behöver $size.';
  }

  @override
  String get updateNoFile => 'Den här versionen har ingen fil för din enhet.';

  @override
  String get updateOpenPage => 'Öppna versionens sida';

  @override
  String updateUpToDate(String when) {
    return 'Uppdaterad · kontrollerades $when';
  }

  @override
  String updateIsAvailable(String version) {
    return 'SkyStream $version är tillgänglig';
  }

  @override
  String updateComing(String percent) {
    return 'Laddar ner · $percent';
  }

  @override
  String get updateReadyLine => 'Redo att installeras';

  @override
  String get updateChecking => 'Kontrollerar…';

  @override
  String get updateNeverChecked => 'Har inte kontrollerats ännu';

  @override
  String get updateCheckNoNetwork => 'Kunde inte kontrollera: inget nätverk';

  @override
  String get updateCheckNoAnswer =>
      'Kunde inte kontrollera: GitHub svarade inte';

  @override
  String get updateCheckTooMany =>
      'Kunde inte kontrollera: för många förfrågningar. Försök igen senare.';

  @override
  String get updateCheckUnread =>
      'Kunde inte kontrollera: svaret från GitHub gick inte att läsa';

  @override
  String get providersAllOff => 'Dina leverantörer är avstängda';

  @override
  String get providersAllOffBody => 'Slå på en under Tillägg.';

  @override
  String get playerKeepRunningChannel => 'Torrenter i en annan spelare';

  @override
  String get playerKeepRunningTitle => 'SkyStream fortsätter köras';

  @override
  String get playerKeepRunningText =>
      'Den andra spelaren får sin video härifrån. ”Stoppa” avslutar den där också.';

  @override
  String get playerKeepRunningStop => 'Stoppa';

  @override
  String extFaultOtherSystem(String what, String system, String page) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'Det här är en add-on för $system. Lägg till den under $page.',
      'other':
          'Det här är en tilläggskälla för $system. Lägg till den under $page.',
    });
    return '$_temp0';
  }

  @override
  String get extHubChecking => 'Kontrollerar…';

  @override
  String extHubCheckingOf(int done, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: 'Kontrollerar $done av $total tilläggskällor…',
      one: 'Kontrollerar $total tilläggskälla…',
    );
    return '$_temp0';
  }

  @override
  String extHubUpdating(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Uppdaterar $count leverantörer…',
      one: 'Uppdaterar $count leverantör…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOffline => 'Offline · leverantörer fungerar';

  @override
  String extHubAttention(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count behöver åtgärdas',
      one: '$count behöver åtgärdas',
    );
    return '$_temp0';
  }

  @override
  String extHubNotCheckedOne(String name) {
    return 'Kunde inte kontrollera $name';
  }

  @override
  String extHubNotCheckedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Kunde inte kontrollera $count tilläggskällor',
      one: 'Kunde inte kontrollera $count tilläggskälla',
    );
    return '$_temp0';
  }

  @override
  String extHubUpdated(int count) {
    return '$count uppdaterades';
  }

  @override
  String get extHubUpToDate => 'Allt är uppdaterat';

  @override
  String get extHubAutomatic => 'Automatisk uppdatering';

  @override
  String get extNotChecked => 'Har inte kontrollerats ännu';

  @override
  String extChecked(String when) {
    return 'kontrollerades $when';
  }

  @override
  String get extAgoNow => 'nyss';

  @override
  String extAgoMinutes(int count) {
    return 'för $count min sedan';
  }

  @override
  String extAgoHours(int count) {
    return 'för $count tim sedan';
  }

  @override
  String extAgoDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'för $count dagar sedan',
      one: 'för $count dag sedan',
    );
    return '$_temp0';
  }

  @override
  String get extRowInstalling => 'Installerar…';

  @override
  String extRowUpdatingTo(String version) {
    return 'Uppdaterar till $version…';
  }

  @override
  String get extRowUpdating => 'Uppdaterar…';

  @override
  String get extRowRemoving => 'Tar bort…';

  @override
  String get extRowLoading => 'Laddar…';

  @override
  String get extRowInstallFailed => 'Kunde inte installeras';

  @override
  String extRowUpdateFailedTo(String version) {
    return 'Uppdateringen till $version misslyckades';
  }

  @override
  String get extRowUpdateFailed => 'Uppdateringen misslyckades';

  @override
  String get extRowRemoveFailed => 'Kunde inte tas bort';

  @override
  String extRowUpdatedTo(String version) {
    return 'Uppdaterades till $version';
  }

  @override
  String get extRowUpdated => 'Uppdaterades';

  @override
  String get extRowRemoved => 'Har tagits bort';

  @override
  String extRowNewer(String version) {
    return 'Version $version är tillgänglig';
  }

  @override
  String extCheckRunning(String host) {
    return 'Verifiering hos $host…';
  }

  @override
  String extCheckUnreachable(String host) {
    return '$host svarar inte';
  }

  @override
  String extCheckBlocked(String host) {
    return '$host blockerar appen';
  }

  @override
  String extCheckElsewhere(String host) {
    return '$host leder till en annan webbplats';
  }

  @override
  String extCheckNotCleared(String host) {
    return '$host kräver fortfarande verifiering';
  }

  @override
  String get extCheckOutdated => 'Kräver en nyare Android System WebView';

  @override
  String extCheckRefused(String host) {
    return '$host nekar fortfarande appen';
  }

  @override
  String extCheckKeepsAsking(String host) {
    return '$host ber om verifiering gång på gång';
  }

  @override
  String get extInstallCopy => 'Installera härifrån';

  @override
  String extInstallNamed(String name) {
    return 'Installera $name';
  }

  @override
  String extInstallCopyNamed(String name) {
    return 'Installera $name härifrån';
  }

  @override
  String get extNotInAnyRepository => 'Utan tilläggskälla';

  @override
  String get extBadgeDown => 'Nere';

  @override
  String get extBadgeSlow => 'Långsamt';

  @override
  String get extBadgeBeta => 'Beta';

  @override
  String get extBadgeNew => 'Nyhet';

  @override
  String extCountProviders(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString leverantörer',
      one: '$countString leverantör',
    );
    return '$_temp0';
  }

  @override
  String extCountInstalled(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString har installerats';
  }

  @override
  String extCountNew(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString nyheter',
      one: '$countString nyhet',
    );
    return '$_temp0';
  }

  @override
  String get extRepoEmpty => 'Listar inget';

  @override
  String get extRepoFailed => 'Kunde inte laddas';

  @override
  String extRepoFrom(String name) {
    return 'Från $name';
  }

  @override
  String extCollectionFollows(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Följer $countString tilläggskällor',
      one: 'Följer $countString tilläggskälla',
    );
    return '$_temp0';
  }

  @override
  String get extSectionListed => 'I tilläggskällor';

  @override
  String extSearchHint(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Sök bland $countString leverantörer',
      one: 'Sök bland $countString leverantör',
      zero: 'Sök leverantörer',
    );
    return '$_temp0';
  }

  @override
  String extNoMatch(String query) {
    return 'Ingen leverantör matchar ”$query”';
  }

  @override
  String get extNothingInstalled =>
      'Inget är installerat ännu. Öppna en tilläggskälla nedan för att installera leverantörer.';

  @override
  String get extFirstRunTitle =>
      'Lägg till en tilläggskälla för att få leverantörer';

  @override
  String get extFirstRunBody =>
      'Tilläggskällor listar de leverantörer du kan installera. Klistra in en adress eller skriv en kod.';

  @override
  String get extAddRepository => 'Lägg till tilläggskälla';

  @override
  String get refreshRepository => 'Läs in igen';

  @override
  String extensionSystemOff(String system) {
    return '$system är av';
  }

  @override
  String extFormSubtitle(String version) {
    return 'Inställningar · version $version';
  }

  @override
  String get extFormProviders => 'Leverantörer';

  @override
  String get extFormNoneOn => 'Ingen av leverantörerna är på';

  @override
  String get extFormAddress => 'Webbplatsens adress';

  @override
  String get extFormAddressOwn => 'Tilläggets egen';

  @override
  String get extFormAddressOther => 'En annan adress…';

  @override
  String get extFormNothing => 'Det finns inget att ställa in här.';

  @override
  String get extFormSwitchOn =>
      'Slå på tillägget för att se alla inställningar.';

  @override
  String get extFormNotRunning => 'Tillägget körs inte just nu';

  @override
  String get extFormReading => 'Läser inställningarna…';

  @override
  String extFormMissing(String reason) {
    return 'Vissa inställningar kan saknas: $reason';
  }

  @override
  String get extFormDiscardTitle => 'Kasta dina ändringar?';

  @override
  String get extFormDiscard => 'Kasta';

  @override
  String get extFormKeepEditing => 'Fortsätt redigera';

  @override
  String get extFormNotSaved =>
      'Kunde inte spara. Dina ändringar finns kvar här. Försök igen.';

  @override
  String get extFormNoRoom =>
      'Kunde inte spara: enheten har inget utrymme kvar. Dina ändringar finns kvar här. Frigör lite utrymme och spara igen.';

  @override
  String get extFormSaved => 'Inställningarna har sparats';

  @override
  String extFormProvidersOff(int off, int all) {
    String _temp0 = intl.Intl.pluralLogic(
      off,
      locale: localeName,
      other: '$off av $all leverantörer är av',
      one: '$off av $all leverantörer är av',
    );
    return '$_temp0';
  }

  @override
  String extSwapUnknown(String version, String repoName) {
    return 'Detta installerar version $version från $repoName i stället för kopian du har, och därefter kommer uppdateringarna bara från $repoName.';
  }

  @override
  String extSwapKeeps(String repoName) {
    return 'Det du har ställt in i tillägget, även lösenord, stannar hos kopian du har nu och kommer tillbaka om du går tillbaka till den. Den nya kopian börjar från noll. Installera den bara om du litar på $repoName.';
  }

  @override
  String playerGoOnFrom(String time) {
    return 'Fortsätt från $time';
  }

  @override
  String playerGoOnFromOtherDevice(String time) {
    return 'Fortsätt från $time, där du slutade på en annan enhet';
  }

  @override
  String extInstallFrom(String name) {
    return 'Installera från $name';
  }

  @override
  String get extDetailUpdatesFrom => 'Uppdateringar från';

  @override
  String get extDetailAlsoIn => 'Finns också i';

  @override
  String extDetailVersionNewer(String version, String newer) {
    return '$version ($newer finns)';
  }

  @override
  String get extDetailAuthors => 'Utvecklare';

  @override
  String get extDetailLanguages => 'Språk';

  @override
  String get extDetailTypes => 'Typer';

  @override
  String get extDetailSize => 'Storlek';

  @override
  String get extDetailPackage => 'Paket-ID';

  @override
  String get extDetailUnlisted =>
      'Fungerar fortfarande, men får inga fler uppdateringar';

  @override
  String extDetailUndo(String name) {
    return 'Installera igen från $name för att ångra';
  }

  @override
  String extRemoveBody(String name) {
    return 'Bokmärken från $name blir kvar. Det du har ställt in i tillägget, även lösenord, finns kvar på enheten tills du raderar det.';
  }

  @override
  String get extForget => 'Radera inställningarna';

  @override
  String extForgetTitle(String name) {
    return 'Radera inställningarna för $name?';
  }

  @override
  String get extForgetBody =>
      'Allt som tillägget har sparat på enheten försvinner, även lösenord. Om du installerar det igen börjar det från noll.';

  @override
  String extForgotten(String name) {
    return 'Inställningarna för $name har raderats';
  }

  @override
  String extToastInstalled(String name) {
    return '$name har installerats';
  }

  @override
  String extToastUpdated(String name) {
    return '$name har uppdaterats';
  }

  @override
  String extToastInstallFailed(String name) {
    return 'Kunde inte installera $name';
  }

  @override
  String extToastUpdateFailed(String name) {
    return 'Kunde inte uppdatera $name';
  }

  @override
  String extToastRemoveFailed(String name) {
    return 'Kunde inte ta bort $name';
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
          'Detta tar bort tilläggskällan och de $countString leverantörer som installerats från den.',
      one:
          'Detta tar bort tilläggskällan och $countString leverantör som installerats från den.',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveRepoOnly => 'Detta tar bort tilläggskällan.';

  @override
  String get extRemoveRepoNothing => 'Inget är installerat från den.';

  @override
  String extRemoveRepoMoves(int count, String name) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$countString leverantörer blir kvar och får sina uppdateringar från $name.',
      one:
          '$countString leverantör blir kvar och får sina uppdateringar från $name.',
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
          '$countString leverantörer blir kvar, men får inga fler uppdateringar.',
      one:
          '$countString leverantör blir kvar, men får inga fler uppdateringar.',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveRepoSettings =>
      'De tillhörande inställningarna, även lösenord, finns kvar på enheten.';

  @override
  String extRemoveRepoUnfollows(String name) {
    return '$name följs inte längre.';
  }

  @override
  String get extRemoveRepoChanged => 'Något har ändrats under tiden.';

  @override
  String extSwapRemoved(String version, String repoName) {
    return 'Detta installerar version $version från $repoName, och därefter kommer uppdateringarna bara från $repoName.';
  }

  @override
  String extSwapLeft(String repoName) {
    return 'Det som den borttagna kopian har lämnat kvar på enheten, även lösenord, tillhör den, och den nya kopian kan inte läsa det. Installera den nya bara om du litar på $repoName.';
  }

  @override
  String get debrid => 'Debrid';

  @override
  String get debridAbout =>
      'Spelar torrenter genom din debridtjänst, som direktlänkar.';

  @override
  String get debridNotPremium => 'Inget premiumkonto';

  @override
  String debridCodeRefused(String service) {
    return '$service godtar inte koden längre';
  }

  @override
  String get debridCodeUnread => 'Den sparade koden kan inte läsas just nu';

  @override
  String get debridStoreUnread =>
      'Den skyddade lagringen kan inte läsas just nu';

  @override
  String get debridService => 'Tjänst';

  @override
  String get debridCode => 'Kod';

  @override
  String get debridShowCode => 'Visa kod';

  @override
  String debridCodeFrom(String page) {
    return 'Kopiera den från $page.';
  }

  @override
  String debridCodeNeeded(String service) {
    return 'Ange din kod från $service.';
  }

  @override
  String debridCodeNeededUnread(String service) {
    return 'Ange din kod från $service. En sparad kod kan inte läsas just nu.';
  }

  @override
  String get debridCodeSaved => 'En kod är sparad.';

  @override
  String get debridReplace => 'Ersätt';

  @override
  String debridCodeWrong(String service) {
    return '$service säger att koden är fel. Kopiera den igen från din kontosida.';
  }

  @override
  String debridNoAnswer(String service) {
    return '$service svarade inte i tid.';
  }

  @override
  String get debridOffline => 'Du verkar vara offline.';

  @override
  String debridTrouble(String service) {
    return '$service har problem just nu.';
  }

  @override
  String debridTooMany(String service) {
    return '$service fick för många förfrågningar. Vänta en minut.';
  }

  @override
  String debridBlocked(String service) {
    return '$service nekar det här nätverket. Det kan bero på VPN eller din internetoperatör.';
  }

  @override
  String debridLocked(String service) {
    return '$service har låst kontot.';
  }

  @override
  String debridSays(String service, String message) {
    return '$service säger: $message';
  }

  @override
  String debridAnswerUnread(String service) {
    return '$service gav ett svar som SkyStream inte kan läsa. Försök igen senare.';
  }

  @override
  String get debridNotSaved => 'Koden kunde inte sparas. Är disken full?';

  @override
  String get debridNotDeleted => 'Koden kunde inte raderas. Är disken full?';

  @override
  String get debridCodeUnreadNote =>
      'Den sparade koden kan inte läsas just nu. Så länge är debrid av.';

  @override
  String get debridStoreUnreadNote =>
      'Den skyddade lagringen kan inte läsas just nu. Så länge fungerar inte en kod som är sparad där.';

  @override
  String get debridDisconnectBody =>
      'Den sparade koden raderas. För att koppla igen måste du ange den på nytt.';

  @override
  String get libraryReasonDebridSignIn => 'Logga in på din debridtjänst';

  @override
  String get libraryReasonDebridAccount => 'Debridkontot tar inte emot mer nu';

  @override
  String get libraryReasonDebridFetch => 'Debridtjänsten kunde inte hämta det';

  @override
  String get libraryDebridFetches => 'Din debridtjänst hämtar detta';

  @override
  String get libraryNoticeOpen => 'Öppna SkyStream för att fortsätta.';

  @override
  String libraryNoticeCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString nedladdningar',
      one: '$countString nedladdning',
    );
    return '$_temp0';
  }

  @override
  String libraryNoticeFinishedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count nedladdningar är klara',
      one: '$count nedladdning är klar',
    );
    return '$_temp0';
  }

  @override
  String libraryNoticeStoppedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count nedladdningar stoppades',
      one: '$count nedladdning stoppades',
    );
    return '$_temp0';
  }

  @override
  String get libraryNoticeNoMemory =>
      'Väntar tills enheten har mer ledigt arbetsminne';

  @override
  String extInstallAll(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Installera alla ($countString)';
  }

  @override
  String get extAllInstalled => 'Alla är installerade';

  @override
  String get extStop => 'Stoppa';

  @override
  String extInstallingOf(int at, int total) {
    final intl.NumberFormat atNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String atString = atNumberFormat.format(at);
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return 'Installerar $atString av $totalString…';
  }

  @override
  String extCountFailed(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString misslyckades';
  }

  @override
  String get extInstallStopped => 'Stoppades';

  @override
  String extCountElsewhere(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString kommer från en annan tilläggskälla',
      one: '$countString kommer från en annan tilläggskälla',
    );
    return '$_temp0';
  }

  @override
  String extInstalledFrom(String name) {
    return 'Installerades från $name';
  }

  @override
  String get extStopFollowing => 'Sluta följa';

  @override
  String extStopFollowingAsk(String name) {
    return 'Sluta följa $name?';
  }

  @override
  String get extStopFollowingBody =>
      'Tilläggskällorna som samlingen har lagt till blir kvar, med sina tillägg. Nya som den listar läggs inte längre till.';

  @override
  String get extCollectionBrought => 'Har lagt till dessa tilläggskällor';

  @override
  String extCollectionMissing(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Ytterligare $count som den listar finns inte här.',
      one: 'Ytterligare $count som den listar finns inte här.',
    );
    return '$_temp0';
  }

  @override
  String get extCollectionBroughtNone =>
      'Ingen av samlingens tilläggskällor finns här.';

  @override
  String get extAddHelp => 'Klistra in en adress, eller skriv en kod.';

  @override
  String get extAddField => 'Tilläggskällans adress eller kod';

  @override
  String get extAddPaste => 'Klistra in';

  @override
  String get extAddNothingToPaste => 'Det finns ingen text att klistra in';

  @override
  String get extAddAdd => 'Lägg till';

  @override
  String get extAddAdding => 'Lägger till…';

  @override
  String extAddReading(int done, int total) {
    return '$done av $total tilläggskällor…';
  }

  @override
  String extAddOpenPage(String page) {
    return 'Öppna $page';
  }

  @override
  String extAddAdded(String name, String what) {
    return '$name har lagts till · $what';
  }

  @override
  String extAddAddedNamed(String name) {
    return '$name har lagts till';
  }

  @override
  String extAddFollowed(int count, String name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tilläggskällor från $name har lagts till',
      one: '$count tilläggskälla från $name har lagts till',
    );
    return '$_temp0';
  }

  @override
  String extAddFollowedSome(int count, int total, String name) {
    return '$count av $total tilläggskällor från $name har lagts till';
  }

  @override
  String extAddAlready(String name) {
    return 'Finns redan · $name';
  }

  @override
  String get extSettingsNeedsAttention => 'Inställningar, behöver åtgärdas';

  @override
  String extNewsUpdatedOne(String name) {
    return '$name har uppdaterats';
  }

  @override
  String extNewsUpdatedTwo(String first, String second) {
    return '$first och $second har uppdaterats';
  }

  @override
  String extNewsUpdated(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count leverantörer har uppdaterats',
      one: '$count leverantör har uppdaterats',
    );
    return '$_temp0';
  }

  @override
  String extNewsFreshOne(String name) {
    return 'Ny leverantör: $name';
  }

  @override
  String extNewsFreshTwo(String first, String second) {
    return 'Nya leverantörer: $first och $second';
  }

  @override
  String extNewsFresh(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count nya leverantörer',
      one: '$count ny leverantör',
    );
    return '$_temp0';
  }

  @override
  String extNewsUpdatedExtensions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tillägg har uppdaterats',
      one: '$count tillägg har uppdaterats',
    );
    return '$_temp0';
  }

  @override
  String extNewsFreshOneExtension(String name) {
    return 'Nytt tillägg: $name';
  }

  @override
  String extNewsFreshTwoExtensions(String first, String second) {
    return 'Nya tillägg: $first och $second';
  }

  @override
  String extNewsFreshExtensions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count nya tillägg',
      one: '$count nytt tillägg',
    );
    return '$_temp0';
  }

  @override
  String extSwapMayKeep(String repoName) {
    return 'Det är okänt vilken tilläggskälla tilläggets inställningar gäller, så den nya kopian kan kanske läsa dem, även lösenord. Installera den bara om du litar på $repoName.';
  }

  @override
  String extSwapGets(String repoName) {
    return 'Det du har ställt in i tillägget, även lösenord, gällde kopian från $repoName, så den nya kopian får det. Installera den bara om du litar på $repoName.';
  }

  @override
  String extSwapKeepsFor(String source, String repoName) {
    return 'Det du har ställt in i tillägget, även lösenord, sparas för kopian från $source. Den nya kopian kan inte läsa det. Installera den bara om du litar på $repoName.';
  }

  @override
  String extSwapGoesBack(String repoName) {
    return 'Det du har ställt in i tillägget, även lösenord, stannar hos kopian du har nu. Den nya kopian får tillbaka det du ställde in när tillägget kom från $repoName. Installera den bara om du litar på $repoName.';
  }

  @override
  String extKeptFrom(String source) {
    return 'Inställningarna för kopian från $source finns kvar. Den här kopian kan inte läsa dem.';
  }

  @override
  String get extKeptOld =>
      'Tidigare inställningar finns kvar, men det är okänt vilken tilläggskälla de gäller. Den här kopian kan inte läsa dem.';

  @override
  String get extKeptUse => 'Använd dem här';

  @override
  String extKeptUseFrom(String source) {
    return 'Använd inställningarna från $source';
  }

  @override
  String get extKeptUseOld => 'Använd tidigare inställningar';

  @override
  String extKeptTitle(String name) {
    return 'Använda de här inställningarna för $name här?';
  }

  @override
  String extKeptBody(String name, String source, String repoName) {
    return 'Den här kopian av $name kan då läsa det du har ställt in för $source, även lösenord, och det du har ställt in i den här kopian försvinner. Gör det bara om du litar på $repoName.';
  }

  @override
  String extKeptBodyOld(String name, String repoName) {
    return 'Det är okänt vilken tilläggskälla de här inställningarna gäller. Den här kopian av $name kan då läsa dem, även lösenord, och det du har ställt in i den här kopian försvinner. Gör det bara om du litar på $repoName.';
  }

  @override
  String extKeptUsed(String name) {
    return '$name använder dem nu';
  }

  @override
  String get titleChannelDetails => 'Kanalinformation';

  @override
  String playerQualityLowered(String quality, String better) {
    return 'Nu i $quality. $better är för tungt för den här enheten.';
  }

  @override
  String get titleDownloadByDebrid => 'Din debridtjänst hämtar detta';

  @override
  String get titleDownloadAllByDebrid =>
      'Din debridtjänst hämtar de här avsnitten';

  @override
  String titleDebridRefused(String service) {
    return '$service nekar koden';
  }

  @override
  String titleDebridRefusedWay(
    String settings,
    String accounts,
    String debrid,
  ) {
    return 'Ange den igen under $settings › $accounts › $debrid.';
  }

  @override
  String extRowMoved(String name) {
    return 'Uppdateringar kommer nu från $name';
  }

  @override
  String get extAboutProvider => 'Om den här leverantören';

  @override
  String extHubPaused(String system) {
    return 'Uppdateringar pausas medan $system är av';
  }

  @override
  String get extNuvioSwitch => 'Nuvio-scrapers';

  @override
  String get extNuvioOn =>
      'Hittar källor för filmer och serier vid sidan av dina andra tillägg.';

  @override
  String get extNuvioOff =>
      'Av: ingen scraper söker efter källor. Inget tas bort.';

  @override
  String get extLeftForgetOne => 'Radera inställningarna';

  @override
  String get extLeftForget => 'Radera deras inställningar';

  @override
  String extLeftBehind(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString leverantörer lämnade kvar inställningar',
      one: '$countString leverantör lämnade kvar inställningar',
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
      other: '$countString lämnade kvar inställningar',
      one: '$countString lämnade kvar inställningar',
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
      other: 'Radera inställningarna för $countString leverantörer?',
      one: 'Radera inställningarna för $countString leverantör?',
    );
    return '$_temp0';
  }

  @override
  String get extLeftBody => 'Lösenorden raderas också. Det går inte att ångra.';

  @override
  String extLeftForgotten(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Inställningarna för $countString leverantörer har raderats',
      one: 'Inställningarna för $countString leverantör har raderats',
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
      other: 'Kunde inte radera inställningarna för $countString leverantörer',
      one: 'Kunde inte radera inställningarna för $countString leverantör',
    );
    return '$_temp0';
  }

  @override
  String get extLeftNone => 'Det finns inga inställningar kvar att radera';

  @override
  String extHubUpdatingExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Uppdaterar $countString tillägg…',
      one: 'Uppdaterar $countString tillägg…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineExtensions => 'Offline · tillägg fungerar';

  @override
  String get extHubAutomaticExtensions => 'Automatisk uppdatering';

  @override
  String extCountExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString tillägg',
      one: '$countString tillägg',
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
      other: 'Sök bland $countString tillägg',
      one: 'Sök bland $countString tillägg',
      zero: 'Sök tillägg',
    );
    return '$_temp0';
  }

  @override
  String extNoMatchExtensions(String query) {
    return 'Inget tillägg matchar ”$query”';
  }

  @override
  String get extNothingInstalledExtensions =>
      'Inget är installerat ännu. Öppna en tilläggskälla nedan för att installera tillägg.';

  @override
  String get extFirstRunExtensionsTitle =>
      'Lägg till en tilläggskälla för att få tillägg';

  @override
  String get extFirstRunExtensionsBody =>
      'Tilläggskällor listar de tillägg du kan installera. Klistra in en adress eller skriv en kod.';

  @override
  String extRemoveRepoGoesExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Detta tar bort tilläggskällan och de $countString tillägg som installerats från den.',
      one:
          'Detta tar bort tilläggskällan och $countString tillägg som installerats från den.',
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
      other: '$countString tillägg blir kvar, men får inga fler uppdateringar.',
      one: '$countString tillägg blir kvar, men får inga fler uppdateringar.',
    );
    return '$_temp0';
  }

  @override
  String get extAboutExtension => 'Om det här tillägget';

  @override
  String get extAboutScraper => 'Om den här scrapern';

  @override
  String extRemoveBodyBookmarks(String name) {
    return 'Bokmärken från $name blir kvar.';
  }

  @override
  String get extAddHelpLink =>
      'Klistra in en adress eller en cloudstreamrepo://-länk, eller skriv en kod.';

  @override
  String get extAddsRepositories => 'Lägger till tilläggskällor';

  @override
  String extNamesAndMore(String names, int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$names och $countString till';
  }

  @override
  String extRowNewerPaused(String version, String system) {
    return 'Version $version är redo. Den installeras när $system är på.';
  }

  @override
  String extAddedBy(String name) {
    return 'Tillagd av $name';
  }

  @override
  String extOpenSite(String host) {
    return 'Öppna $host';
  }

  @override
  String extSupportCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Support ($countString)';
  }

  @override
  String get extWindowOpening => 'Öppnar inställningar…';

  @override
  String get extWindowOpeningMessages => 'Öppnar meddelanden…';

  @override
  String get extWindowNone => 'Har inget inställningsfönster längre';

  @override
  String get extWindowNoMessages => 'Inga meddelanden längre';

  @override
  String get extWindowNotOpened => 'Fönstret kunde inte öppnas';

  @override
  String get extWindowApplying => 'Tillämpar inställningar…';

  @override
  String get extWindowApplied => 'Inställningarna har tillämpats';

  @override
  String get extWindowNotApplied => 'Sparat, men kan inte laddas nu';

  @override
  String get extWindowStopped => 'Fönstret slutade fungera';

  @override
  String extWhy(String what, String why) {
    return '$what: $why';
  }

  @override
  String get libraryOnlyOneHere =>
      'Enheten har lite arbetsminne och använder bara en';

  @override
  String get extFormPassword => 'Ett lösenord är sparat';

  @override
  String get extFormPasswordShut =>
      'Ett lösenord är sparat, men det kan inte läsas just nu';

  @override
  String get extFormPasswordLost =>
      'Det sparade lösenordet kan inte läsas längre';

  @override
  String get extFormPasswordReplace => 'Ersätt';

  @override
  String get extFormPasswordRemove => 'Ta bort';

  @override
  String get extFormPasswordGoes => 'Försvinner när du sparar';

  @override
  String get extFormPasswordEmpty =>
      'Lämna fältet tomt för att behålla det sparade lösenordet.';

  @override
  String get extFormNoNumber => 'Det här är inget tal';

  @override
  String get extFormNotChosen => 'Inget valt';

  @override
  String get extFormDefaults => 'Använd standardvärden';

  @override
  String get extFormShut =>
      'Det sparade lösenordet kan inte läsas just nu, eftersom enhetens skyddade lagring inte svarar. Så länge det är så körs inte den här scrapern.';

  @override
  String get extFormLost =>
      'Vissa sparade inställningar kan inte läsas på den här enheten längre. Den här scrapern körs inte förrän du anger dem igen och sparar.';

  @override
  String get extFormKeyShut =>
      'Kunde inte spara: enhetens skyddade lagring svarar inte. Dina ändringar finns kvar här. Försök igen, eller välj ”Spara ändå”: då måste du ange alla andra lösenord som du har sparat för scrapers på nytt.';

  @override
  String get extFormUnread =>
      'De sparade inställningarna kan inte läsas just nu. De finns kvar.';

  @override
  String extFormNoFields(String reason) {
    return '$reason. De sparade inställningarna finns kvar.';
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

    return '$countString på';
  }

  @override
  String extCountGone(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString togs bort';
  }

  @override
  String get extNotCheckedNow => 'inte kontrollerad';

  @override
  String extSearchHintScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Sök bland $countString scrapers',
      one: 'Sök bland $countString scraper',
      zero: 'Sök scrapers',
    );
    return '$_temp0';
  }

  @override
  String extNoMatchScrapers(String query) {
    return 'Ingen scraper matchar ”$query”';
  }

  @override
  String get extNothingOn =>
      'Ingen scraper är på. Öppna en tilläggskälla nedan för att slå på några.';

  @override
  String get extFirstRunScrapersTitle =>
      'Lägg till en tilläggskälla för att få scrapers';

  @override
  String get extFirstRunScrapersBody =>
      'Tilläggskällor listar de scrapers du kan slå på. Klistra in adressen till en.';

  @override
  String extHubUpdatingScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Uppdaterar $countString scrapers…',
      one: 'Uppdaterar $countString scraper…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineScrapers => 'Offline · scrapers oförändrade';

  @override
  String get extHubAutomaticScrapers => 'Automatisk uppdatering';

  @override
  String get extTest => 'Testa';

  @override
  String get extTesting => 'Testar…';

  @override
  String extTestSources(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString källor',
      one: '$countString källa',
    );
    return '$_temp0';
  }

  @override
  String extTestHeight(String height) {
    return 'upp till ${height}p';
  }

  @override
  String get extTestNone => 'Inga källor för testtiteln';

  @override
  String get extTestNoneWhy =>
      'En scraper för en liten eller regional webbplats kanske helt enkelt inte har den';

  @override
  String get extTestFailed => 'Testet misslyckades';

  @override
  String extTestFailedWhy(String reason) {
    return 'Testet misslyckades: $reason';
  }

  @override
  String get extPasswordMissing => 'Lösenordet saknas';

  @override
  String get extPasswordMissingWhy =>
      'Enheten kan inte läsa det sparade lösenordet. Ange det igen i scraperns inställningar.';

  @override
  String extLeftOut(String name) {
    return 'Kan inte köras samtidigt som $name';
  }

  @override
  String get extLeftOutWhy =>
      'Bara en av de två kan vara på. För att använda den här måste den andra vara av';

  @override
  String get extBadgeOffByDefault => 'Av som standard';

  @override
  String get extBadgeLimited => 'Begränsad';

  @override
  String get extBadgeNotHere => 'Inte för den här enheten';

  @override
  String get extMarkOffByDefault =>
      'Scraperns utvecklare låter den vara av tills du slår på den';

  @override
  String get extMarkLimited =>
      'Scraperns utvecklare säger att den hittar få källor';

  @override
  String get extMarkNotHere =>
      'Scraperns utvecklare gjorde den för andra sorters enheter, så den kan inte slås på här';

  @override
  String get extDetailFormats => 'Format';

  @override
  String get extTurnAllOn => 'Slå på alla';

  @override
  String get extTurnAllOff => 'Stäng av alla';

  @override
  String extTurnedOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString scrapers slogs på',
      one: '$countString scraper slogs på',
      zero: 'Alla var redan på',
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
      other: '$countString scrapers stängdes av',
      one: '$countString scraper stängdes av',
      zero: 'Alla var redan av',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveScrapers =>
      'Dess scrapers tas bort från enheten, tillsammans med sina inställningar och lösenord. Inställningar som också används av en scraper från en annan tilläggskälla blir kvar.';

  @override
  String extRemoveScrapersOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString scrapers från den här tilläggskällan är på.',
      one: '$countString scraper från den här tilläggskällan är på.',
      zero: 'Ingen scraper från den här tilläggskällan är på.',
    );
    return '$_temp0';
  }

  @override
  String get extAddHelpAddress =>
      'Klistra in adressen till manifestet för en tilläggskälla för Nuvio.';

  @override
  String get extAddFieldAddress => 'Tilläggskällans adress';

  @override
  String get libraryFolderLost =>
      'Sparas bland SkyStreams egna filer. Appen kan inte längre använda din tidigare nedladdningsmapp.';

  @override
  String migrationPartFailed(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'Dina inställningar kunde inte föras över.',
      'secrets': 'Dina inloggningsuppgifter kunde inte föras över.',
      'history': 'Din tittarhistorik kunde inte föras över.',
      'library': 'Dina bokmärken kunde inte föras över.',
      'downloads': 'Dina nedladdningar kunde inte föras över.',
      'extensionData':
          'Det som dina tillägg hade sparat kunde inte föras över.',
      'extensions': 'Dina tillägg kunde inte föras över.',
      'other': 'En del av ditt bibliotek kunde inte föras över.',
    });
    return '$_temp0';
  }

  @override
  String get migrationPartHint =>
      'Försök igen, eller hoppa över den här delen. Den finns kvar på enheten.';

  @override
  String migrationStoppedAt(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'Det tog stopp vid dina inställningar.',
      'secrets': 'Det tog stopp vid dina inloggningsuppgifter.',
      'history': 'Det tog stopp vid din tittarhistorik.',
      'library': 'Det tog stopp vid dina bokmärken.',
      'downloads': 'Det tog stopp vid dina nedladdningar.',
      'extensionData': 'Det tog stopp vid det som dina tillägg hade sparat.',
      'extensions': 'Det tog stopp vid dina tillägg.',
      'other': 'Det tog stopp vid en del av ditt bibliotek.',
    });
    return '$_temp0 Försök igen, eller hoppa över den här delen. Den finns kvar på enheten.';
  }

  @override
  String get migrationStoppedAgain =>
      'Försök igen, eller hoppa över resten. Allt finns kvar på enheten.';

  @override
  String get migrationNoRoom => 'Det finns inget utrymme kvar på enheten.';

  @override
  String get migrationNoRoomHint =>
      'Frigör lite utrymme och försök igen. Eller öppna SkyStream nu, så görs ett nytt försök vid nästa start.';

  @override
  String get migrationNoRoomOnly => 'Frigör lite utrymme och försök igen.';

  @override
  String get migrationNotRead =>
      'Uppdateringen av ditt bibliotek blev inte klar.';

  @override
  String get migrationNotReadHint =>
      'Försök igen. Eller öppna SkyStream nu, så görs ett nytt försök vid nästa start.';

  @override
  String get migrationTryAgain => 'Försök igen';

  @override
  String get migrationContinue => 'Hoppa över delen';

  @override
  String get migrationContinueRest => 'Hoppa över resten';

  @override
  String get migrationNotNow => 'Inte nu';

  @override
  String get importNewsTitle => 'Allt följde inte med från den gamla versionen';

  @override
  String importNewsPart(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'Inställningar',
      'secrets': 'Inloggningsuppgifter',
      'history': 'Tittarhistorik',
      'library': 'Bokmärken',
      'downloads': 'Nedladdningar',
      'extensionData': 'Det som tillägg hade sparat',
      'extensions': 'Tillägg',
      'other': 'En del av ditt bibliotek',
    });
    return '$_temp0';
  }

  @override
  String importNewsStays(String settings, String app) {
    return 'Den gamla versionens data finns kvar på enheten. Försök igen nu, eller senare under $settings › $app.';
  }

  @override
  String importNewsExtensions(int count, String settings) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tillägg måste installeras igen',
      one: '$count tillägg måste installeras igen',
    );
    return '$_temp0, under $settings.';
  }

  @override
  String importNewsSignIns(String settings, String accounts) {
    return 'Om du var inloggad hos trackers tidigare kan du logga in igen under $settings › $accounts.';
  }

  @override
  String get homeNoPageBody =>
      'Dina tillägg har ingen sida för Hem. Hitta titlar i Utforska eller med Sök.';

  @override
  String get extAddonsTitle => 'Dina add-ons';

  @override
  String get extAddonsOrder =>
      'Används i den här ordningen. En titels information kommer från den första som har den.';

  @override
  String get extAddonsNone =>
      'Inga add-ons ännu. Lägg till en med dess adress, eller välj en nedan.';

  @override
  String get extAddonLink => 'Länk till add-on';

  @override
  String get extAddonHelp =>
      'Klistra in adressen till en add-on eller dess stremio://-länk. När du har ställt in en på dess webbplats kopierar du länken bakom knappen Install där.';

  @override
  String get extAddonCatalogs => 'Kataloger';

  @override
  String extAddonAnswered(String when) {
    return 'Svarade $when';
  }

  @override
  String extAddonNoAnswer(String when, String reason) {
    return 'Inget svar $when: $reason';
  }

  @override
  String get extAddonNeedsSetup => 'Inte inställd';

  @override
  String get extAddonOffHelps =>
      'Av. Ger fortfarande information och sökning till andra add-ons.';

  @override
  String get extAddonSetUp => 'Ställ in';

  @override
  String extAddonSetUpNamed(String name) {
    return 'Ställ in $name';
  }

  @override
  String extAddonSetUpElsewhere(String host) {
    return 'Ställ in den på en mobil eller dator på $host, och lägg sedan till länken du får.';
  }

  @override
  String get extAddonConfigure => 'Ställ in i webbläsaren';

  @override
  String get extAddonAgain => 'Lägg till igen';

  @override
  String extAddonAgainNamed(String name) {
    return 'Lägg till $name igen';
  }

  @override
  String extAddonPriority(int place, int count) {
    return 'Prioritet $place av $count';
  }

  @override
  String get extAddonMoveUp => 'Flytta upp';

  @override
  String get extAddonMoveDown => 'Flytta ner';

  @override
  String get extAddonCheck => 'Kontrollera den här add-onen';

  @override
  String get extAddonHelps => 'Hjälp andra add-ons';

  @override
  String get extAddonHelpsLine =>
      'Ger information och sökning där andra add-ons saknar det. Utan det går vissa titlar inte att öppna.';

  @override
  String get extAddonRemoveBody =>
      'Dess kataloger och källor försvinner. Bokmärken från den blir kvar, och går att öppna om en annan add-on har titlarna.';

  @override
  String get extAddonRemoveHelps =>
      'Den ger fortfarande information och sökning till andra add-ons.';

  @override
  String extAddonReplaced(String name) {
    return '$name har uppdaterats. De nya inställningarna ersatte de gamla.';
  }

  @override
  String get extAddonServer => 'Server';

  @override
  String get extAddonGives => 'Vad den ger';

  @override
  String get extAddonAbout => 'Om den här add-onen';

  @override
  String extAddonSearchHint(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Sök bland $count add-ons',
      one: 'Sök bland $count add-on',
      zero: 'Sök efter en add-on',
    );
    return '$_temp0';
  }

  @override
  String extAddonNoMatch(String query) {
    return 'Ingen add-on matchar ”$query”';
  }

  @override
  String get extAboutCinemeta =>
      'Stremios egna listor över filmer och serier, med information om dem';

  @override
  String get extAboutOpenSubtitles => 'Undertexter på många språk';

  @override
  String get extDiscoverTitle => 'Upptäck';

  @override
  String extDiscoverFailed(String reason) {
    return 'Upptäck kunde inte laddas: $reason';
  }

  @override
  String get extDiscoverEmpty => 'Stremios lista är tom just nu.';

  @override
  String get extDiscoverOffline =>
      'Du är offline. Försök igen när du är ansluten.';

  @override
  String get extDiscoverUnread =>
      'Stremios lista kunde inte läsas. Försök igen senare.';

  @override
  String extHubCheckingAddons(int done, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: 'Kontrollerar $done av $total add-ons…',
      one: 'Kontrollerar $total add-on…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineAddons => 'Offline · kräver anslutning';

  @override
  String extHubNotCheckedAddons(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Kunde inte kontrollera $count add-ons',
      one: 'Kunde inte kontrollera $count add-on',
    );
    return '$_temp0';
  }

  @override
  String get extHubAutomaticAddons => 'Automatisk uppdatering';

  @override
  String get extUpdateWebView => 'Uppdatera WebView';

  @override
  String get libraryAllDownloads => 'Alla nedladdningar';

  @override
  String extHomeShows(String name) {
    return 'Hem visar nu $name';
  }

  @override
  String get extAddonOnExplore => 'Dess kataloger finns i Utforska';

  @override
  String get extensionPageAsks => 'En webbsida';

  @override
  String get extListInstalled => 'Allt som är installerat';

  @override
  String get extReposInUse => 'Används';

  @override
  String get extReposMore => 'Andra tilläggskällor';

  @override
  String extSearchRepositories(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Sök bland $countString tilläggskällor',
      one: 'Sök bland $countString tilläggskälla',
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

    return '$countString av $totalString har installerats';
  }

  @override
  String extOnOfTotal(int count, int total) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return '$countString av $totalString är på';
  }

  @override
  String playerSubtitleKeyRefused(
    String service,
    String settings,
    String accounts,
  ) {
    return '$service godtar inte din nyckel. Ange den igen under $settings › $accounts.';
  }

  @override
  String playerSubtitleSignInRefused(
    String service,
    String settings,
    String accounts,
  ) {
    return '$service godtar inte ditt namn eller lösenord. Ange dem igen under $settings › $accounts.';
  }

  @override
  String get extReposFollowed => 'Listor du följer';

  @override
  String playerQualityLoweredSlow(String quality, String better) {
    return 'Nu i $quality. Anslutningen är för långsam för $better.';
  }

  @override
  String playerSourceChangedSlow(String source, String before) {
    return 'Nu från $source. $before laddade för långsamt.';
  }

  @override
  String playerTooSlowOffer(String options, String tab) {
    return 'Källan laddar för långsamt. Andra: $options › $tab';
  }

  @override
  String playOnDevice(String name) {
    return 'Spela på $name';
  }

  @override
  String playOnSent(String name) {
    return 'Skickat till $name';
  }

  @override
  String playOnNotReached(String name) {
    return '$name svarar inte. Öppna SkyStream där. Båda enheterna måste vara på samma wifi.';
  }

  @override
  String playOnRefused(String name) {
    return '$name kunde inte öppna titeln.';
  }

  @override
  String get phoneRemote => 'Mobilen som fjärrkontroll';

  @override
  String get phoneRemoteLineHere => 'Styr SkyStream här med en mobil';

  @override
  String get phoneRemoteLinePhone => 'Styr SkyStream på din tv eller dator';

  @override
  String get remoteAllow => 'Låt mobiler styra SkyStream';

  @override
  String get remoteAllowLine => 'Via ditt hemnätverk, utan internet';

  @override
  String get remoteStepNetwork => 'Anslut mobilen till samma hemnätverk.';

  @override
  String remoteStepOpen(String settings, String page) {
    return 'Öppna SkyStream på mobilen och gå till $settings › $page.';
  }

  @override
  String remoteStepChoose(String name) {
    return 'Välj $name där och skriv den här koden:';
  }

  @override
  String get remoteScan => 'Eller skanna QR-koden med mobilens kamera.';

  @override
  String get remoteQrCode => 'QR-kod som ansluter en mobil';

  @override
  String remoteAddressHere(String address) {
    return 'Hittar mobilen inte den här enheten? Skriv in adressen där: $address';
  }

  @override
  String get remoteCodeSpent => 'För många felaktiga koder har skrivits in.';

  @override
  String get remotePhones => 'Mobiler';

  @override
  String get remotePhoneUnnamed => 'En mobil';

  @override
  String get remoteForgetPhone =>
      'Mobilen kan inte styra SkyStream här förrän du ansluter den igen.';

  @override
  String get remoteForgetDevice =>
      'Den här mobilen kan inte styra enheten förrän du ansluter dem till varandra igen.';

  @override
  String get remoteNotSeen =>
      'Mobiler hittar inte den här enheten av sig själva. Skriv in adressen på mobilen.';

  @override
  String get remoteNotAllowed =>
      'SkyStream får inte söka efter enheter i ditt nätverk. Tillåt det i enhetens inställningar, under ”Lokalt nätverk”.';

  @override
  String get remoteNotOpened => 'Fjärrstyrningen kunde inte slås på.';

  @override
  String get remoteNoNetwork =>
      'Den här enheten är inte ansluten till något hemnätverk.';

  @override
  String get remoteWindows =>
      'Kommer ingen mobil fram? Ställ in nätverket som ”Privat nätverk” i Windows. Om det inte räcker måste en administratör tillåta SkyStream i brandväggen.';

  @override
  String get remoteYourDevices => 'Dina enheter';

  @override
  String get remoteNearby => 'I det här nätverket';

  @override
  String get remoteLooking => 'Söker efter tv-apparater och datorer…';

  @override
  String remoteHowTo(String settings, String page) {
    return 'Öppna SkyStream på tv:n eller datorn, gå till $settings › $page och slå på fjärrstyrningen. Båda enheterna måste vara på samma wifi. Nätverk som håller enheter isär, till exempel på hotell, fungerar inte.';
  }

  @override
  String get remoteTypeAddress => 'Skriv in en adress';

  @override
  String get remoteTypeAddressLine =>
      'Den står på tv:n eller datorn, under koden';

  @override
  String get remoteAddress => 'Adress';

  @override
  String get remoteAddressWrong => 'Det är ingen adress i ett hemnätverk';

  @override
  String get remoteNobodyThere => 'SkyStream svarar inte på den här adressen';

  @override
  String remoteCodeHelp(String name) {
    return 'Skriv in de sex siffrorna som $name visar.';
  }

  @override
  String get remoteConnect => 'Anslut';

  @override
  String remoteInvite(String name) {
    return 'Ansluta den här mobilen till $name?';
  }

  @override
  String get remoteInviteBody => 'Mobilen kan då styra SkyStream där.';

  @override
  String remoteInviteKnown(String name) {
    return 'Enheten $name är redan ansluten. Anslut den igen bara om du just har skannat koden på dess skärm.';
  }

  @override
  String get remoteWrongCode =>
      'Koden är fel. Titta på skärmen och skriv in den igen.';

  @override
  String remoteShowsNone(String name, String settings, String page) {
    return '$name visar ingen kod just nu. Öppna $settings › $page där.';
  }

  @override
  String remoteBusy(String name) {
    return 'Enheten $name är upptagen med en annan mobil. Försök igen om en stund.';
  }

  @override
  String remoteForgotten(String name) {
    return '$name känner inte längre igen den här mobilen. Anslut igen.';
  }

  @override
  String remoteVersions(String name) {
    return 'Uppdatera SkyStream på den här mobilen och på $name.';
  }

  @override
  String remoteConnecting(String name) {
    return 'Ansluter till $name…';
  }

  @override
  String remotePlayingOn(String name) {
    return 'Spelas på $name';
  }

  @override
  String remoteTitleLooking(String title) {
    return 'Söker efter ”$title”…';
  }

  @override
  String remoteTitleMissing(String title) {
    return 'Inget av dina tillägg har ”$title”.';
  }

  @override
  String get remoteButtons => 'Knappar';

  @override
  String get remoteKeyboard => 'Tangentbord';

  @override
  String remoteTypeOn(String name) {
    return 'Skriv på $name';
  }

  @override
  String get remoteTypeHidden => 'Det som redan står där visas inte här.';

  @override
  String get remoteUp => 'Upp';

  @override
  String get remoteDown => 'Ner';

  @override
  String get profiles => 'Profiler';

  @override
  String get profilesLine => 'Egen historik och egna bokmärken för var och en';

  @override
  String get profilesNote =>
      'Varje profil har egen historik, egna bokmärken och egna trackerkonton.';

  @override
  String get profilesSwitch =>
      'Tryck på bilden högst upp på Hem för att byta profil.';

  @override
  String get profileSwitch => 'Byt profil';

  @override
  String get profileWho => 'Vem tittar?';

  @override
  String get profileAdd => 'Lägg till profil';

  @override
  String get profilesEdit => 'Redigera profiler';

  @override
  String get profileEdit => 'Redigera profil';

  @override
  String get profileFirst => 'Profil 1';

  @override
  String profileLocked(String name) {
    return '$name, kräver PIN-kod';
  }

  @override
  String get profileName => 'Namn';

  @override
  String get profileNameNeeded => 'Skriv ett namn';

  @override
  String profileNameLong(int count) {
    return 'Högst $count tecken';
  }

  @override
  String profilesFull(int count) {
    return 'Det finns plats för $count profiler på den här enheten';
  }

  @override
  String get profilePin => 'PIN-kod';

  @override
  String get profilePinAsked => 'Krävs när den här profilen öppnas';

  @override
  String get profilePinChange => 'Ändra PIN-kod';

  @override
  String profilePinOf(String name) {
    return 'PIN-kod för $name';
  }

  @override
  String get profilePinChoose => 'Välj en PIN-kod';

  @override
  String get profilePinAgain => 'Skriv den en gång till';

  @override
  String get profilePinDiffers => 'PIN-koderna är inte likadana. Välj på nytt.';

  @override
  String get profilePinNote => 'Fyra siffror';

  @override
  String profilePinWrong(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Fel PIN-kod. $count försök kvar',
      one: 'Fel PIN-kod. $count försök kvar',
    );
    return '$_temp0';
  }

  @override
  String profilePinWait(String time) {
    return 'För många felaktiga PIN-koder. Försök igen om $time';
  }

  @override
  String profilePinDigits(int count, int all) {
    return '$count av $all siffror';
  }

  @override
  String get profilePinDelete => 'Radera sista siffran';

  @override
  String get profilePinForgot => 'Glömt PIN-koden?';

  @override
  String profileForgetTitle(String name) {
    return 'Ta bort profilen ”$name” från den här enheten?';
  }

  @override
  String profileEmptyTitle(String name) {
    return 'Rensa profilen ”$name” på den här enheten?';
  }

  @override
  String get profileForgetBody =>
      'En glömd PIN-kod kan inte visas eller hoppas över. Detta raderar profilens historik, bokmärken, ”Sett”-markeringar och inloggningsuppgifter för trackers på den här enheten.';

  @override
  String get profileForget => 'Ta bort';

  @override
  String get profileEmpty => 'Rensa';

  @override
  String get profileDelete => 'Radera profil';

  @override
  String profileDeleteTitle(String name) {
    return 'Radera profilen ”$name”?';
  }

  @override
  String get profilesResetOthers =>
      'De andra profilerna på enheten raderas, med allt som finns i dem.';

  @override
  String get profileDeleteBody =>
      'Detta raderar profilens historik, bokmärken, ”Sett”-markeringar och inloggningsuppgifter för trackers, även på dina andra enheter om de är synkade.';

  @override
  String get profileKeptApart => 'Eget för varje profil';

  @override
  String get profileOwnHistory => 'Historik, bokmärken, ”Sett”-markeringar';

  @override
  String get profileOwnHistoryNote => 'Varje profil har sina egna';

  @override
  String get profileOwnTrackers => 'Trackerkonton';

  @override
  String get profileShared =>
      'Tillägg, nedladdningar och appinställningar delas av alla på den här enheten.';

  @override
  String get profilePinIsALock =>
      'En PIN-kod håller andra borta från en profil. Den krypterar ingenting.';

  @override
  String get profileFaceSmile => 'Leende';

  @override
  String get profileFaceLaugh => 'Skrattande';

  @override
  String get profileFaceShades => 'Solglasögon';

  @override
  String get profileFaceSurprise => 'Förvånad';

  @override
  String get profileFaceSquint => 'Hopknipna ögon';

  @override
  String get profileFaceWink => 'Blinkar med ena ögat';

  @override
  String get profileFaceSleep => 'Sovande';

  @override
  String get profileFaceTongue => 'Räcker ut tungan';

  @override
  String get backupAndSync => 'Säkerhetskopia & synkning';

  @override
  String get backupAndSyncLine =>
      'Spara dina data i en fil eller hämta tillbaka dem';

  @override
  String get backupAndSyncLineBoth =>
      'Dina data på alla dina enheter, eller i en fil';

  @override
  String get backup => 'Säkerhetskopia';

  @override
  String get backupSave => 'Spara säkerhetskopia';

  @override
  String get backupSaveLine =>
      'Historik, bokmärken, tillägg och inställningar i en fil';

  @override
  String get backupRestoreFrom => 'Återställ från en fil';

  @override
  String get backupRestoreFromLine => 'Du ser först vad som finns i den';

  @override
  String get backupUndo => 'Ångra senaste återställningen';

  @override
  String get backupUndoLine => 'Möjligt tills SkyStream stängs';

  @override
  String get backupProtect => 'Skydda med lösenord';

  @override
  String get backupOpenNote =>
      'Alla som har filen kan läsa den. Därför är dina inloggningsuppgifter, API-nycklar, add-on-adresser och det som tillägg har sparat inte med.';

  @override
  String get backupSealedNote =>
      'Allt kommer med i filen, även dina inloggningsuppgifter. Utan lösenordet kan ingen öppna filen. Det går inte att återställa lösenordet.';

  @override
  String get backupPasswordAgain => 'Lösenordet en gång till';

  @override
  String backupPasswordShort(int count) {
    return 'Minst $count tecken';
  }

  @override
  String get backupPasswordDiffers => 'Lösenorden är inte likadana';

  @override
  String get backupNobody => 'Kryssa i en profil';

  @override
  String get backupSaveShort =>
      'Vissa inloggningsuppgifter eller nycklar kunde inte läsas och saknas i filen.';

  @override
  String get backupSaved => 'Säkerhetskopian är sparad';

  @override
  String get backupSaveFailed => 'Säkerhetskopian kunde inte sparas';

  @override
  String backupNoneFound(String folder) {
    return 'Ingen säkerhetskopia i $folder som SkyStream kan se';
  }

  @override
  String get backupOtherFile => 'Välj en annan fil';

  @override
  String get backupNoWindow =>
      'Enheten har inget fönster för att välja en fil.';

  @override
  String get backupNotOne => 'Filen är ingen säkerhetskopia från SkyStream.';

  @override
  String get backupNewer =>
      'Säkerhetskopian är från en nyare version av SkyStream. Uppdatera appen först.';

  @override
  String get backupDamaged => 'Säkerhetskopian är skadad eller ofullständig.';

  @override
  String get backupTooLarge => 'Det här är för stort för en säkerhetskopia.';

  @override
  String get backupOpenHelp =>
      'Säkerhetskopian är skyddad. Skriv lösenordet som den sparades med.';

  @override
  String get backupOpen => 'Öppna säkerhetskopia';

  @override
  String get backupWrongPassword => 'Det är inte säkerhetskopians lösenord';

  @override
  String get backupRestore => 'Återställ';

  @override
  String backupFrom(String system, String date) {
    return 'Säkerhetskopia av SkyStream från $system, $date';
  }

  @override
  String backupFromDate(String date) {
    return 'Säkerhetskopia av SkyStream, $date';
  }

  @override
  String get backupTrust =>
      'Återställ bara en säkerhetskopia som du själv har gjort eller som du litar på.';

  @override
  String get backupHistory => 'Historik och ”Sett”-markeringar';

  @override
  String backupTitles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count titlar',
      one: '$count titel',
    );
    return '$_temp0';
  }

  @override
  String backupEpisodes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count avsnitt',
      one: '$count avsnitt',
    );
    return '$_temp0';
  }

  @override
  String backupRepositories(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tilläggskällor',
      one: '$count tilläggskälla',
    );
    return '$_temp0';
  }

  @override
  String get backupSettingsHold => 'Spelare, undertexter, nätverk och mer';

  @override
  String get backupAccountsHold =>
      'Inloggningsuppgifter, lösenord och API-nycklar';

  @override
  String get backupAccountsNone => 'Bara i en säkerhetskopia med lösenord';

  @override
  String get backupNone => 'Finns inte i den här säkerhetskopian';

  @override
  String get backupHere => 'Det som finns på enheten nu';

  @override
  String get backupKeep => 'Behåll och lägg till';

  @override
  String get backupKeepNote =>
      'Allt här blir kvar. Om något finns på båda ställena gäller det nyaste.';

  @override
  String get backupReplace => 'Ersätt';

  @override
  String get backupNotWhole =>
      'En del av filen saknas eller kan inte läsas. Därför kan den bara läggas till det som finns här, och inget ersätts.';

  @override
  String get backupReplaceNote =>
      'Det du kryssar i blir som i säkerhetskopian. Det som inte finns i säkerhetskopian raderas från den här enheten.';

  @override
  String get backupReplaceTitle => 'Ersätta det som finns här?';

  @override
  String get backupCanUndo => 'Du kan ångra detta tills SkyStream stängs.';

  @override
  String get backupRestored => 'Säkerhetskopian är återställd';

  @override
  String backupAdded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count poster har lagts till',
      one: '$count post har lagts till',
    );
    return '$_temp0';
  }

  @override
  String backupChanged(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count har ändrats',
      one: '$count har ändrats',
    );
    return '$_temp0';
  }

  @override
  String backupRemoved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count har raderats',
      one: '$count har raderats',
    );
    return '$_temp0';
  }

  @override
  String get backupNothingNew => 'Allt fanns redan här.';

  @override
  String backupUnread(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count poster kunde inte läsas.',
      one: '$count post kunde inte läsas.',
    );
    return '$_temp0';
  }

  @override
  String backupAddonsByHand(String names) {
    return 'Lägg själv till dessa tilläggskällor och add-ons igen, deras adresser finns inte i filen: $names';
  }

  @override
  String get backupStartsAnew =>
      'SkyStream startar nu om så att inloggningsuppgifterna börjar gälla.';

  @override
  String get backupRestoreFailed =>
      'Allt kom inte tillbaka. Försök igen, eller ångra under Säkerhetskopia & synkning.';

  @override
  String get backupUndoTitle => 'Ångra senaste återställningen?';

  @override
  String get backupUndoBody =>
      'Det som säkerhetskopian lade till eller ändrade blir som det var innan. Det du har ändrat sedan dess blir kvar. Tillägg som installerades blir också kvar.';

  @override
  String get backupUndoKeepsAccounts =>
      'Dina inloggningsuppgifter förblir som de är nu, eftersom inte alla kunde läsas före återställningen.';

  @override
  String get backupUndone => 'Återställningen är ångrad';

  @override
  String get collections => 'Samlingar';

  @override
  String get collectionsAllBookmarks => 'Alla bokmärken';

  @override
  String get collectionNew => 'Ny samling';

  @override
  String get collectionAdd => 'Lägg till i en samling';

  @override
  String collectionTitles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count titlar',
      one: '$count titel',
      zero: 'Inga titlar än',
    );
    return '$_temp0';
  }

  @override
  String get collectionName => 'Namn';

  @override
  String collectionNameFault(int count) {
    return 'Ge samlingen ett namn med högst $count tecken.';
  }

  @override
  String get collectionRename => 'Byt namn';

  @override
  String get collectionChangeOrder => 'Ändra ordning';

  @override
  String get collectionOrderByRemote =>
      'Tryck på OK för att ta tag i en titel, flytta den med pilarna och tryck sedan på OK igen.';

  @override
  String get fieldPressOk => 'Tryck på OK för att skriva';

  @override
  String get collectionOrderByHand =>
      'Dra titlarna till den ordning du vill ha.';

  @override
  String collectionPlace(int number, int count) {
    return '$number av $count';
  }

  @override
  String collectionDeleteAsk(String name) {
    return 'Radera ”$name”?';
  }

  @override
  String get collectionDeleteKeeps =>
      'Titlarna i den blir kvar bland dina bokmärken.';

  @override
  String get collectionTakeOut => 'Ta bort från den här samlingen';

  @override
  String collectionAdded(String name) {
    return 'Lades till i ”$name”';
  }

  @override
  String collectionTakenOut(String name) {
    return 'Togs bort från ”$name”';
  }

  @override
  String get collectionEmpty =>
      'Välj ”Lägg till i en samling” i en titels meny för att lägga till den.';

  @override
  String get sync => 'Synkning';

  @override
  String get syncLine =>
      'Historik, bokmärken, ”Sett”-markeringar, tillägg och inställningar. Allt krypteras innan det lämnar den här enheten.';

  @override
  String get syncLater =>
      'Servern går inte att nå just nu. Appen försöker igen av sig själv.';

  @override
  String get syncWaiting =>
      'Ansluten. Öppna SkyStream på din andra enhet också, så att det som finns där kan komma hit.';

  @override
  String get syncGone =>
      'Synkningen har avslutats: på en annan enhet, eller för att den här inte har använts på länge. Det som finns här blir kvar. Slå på synkningen igen eller skriv in en kod för att fortsätta.';

  @override
  String get syncTooOld =>
      'En annan enhet har en nyare version av SkyStream. Uppdatera appen på den här enheten för att fortsätta synka.';

  @override
  String get syncStuck =>
      'Synkningen kan inte fortsätta: enhetens nyckelring är låst, eller så är lagringsutrymmet fullt. Appen försöker igen av sig själv.';

  @override
  String get syncHeld =>
      'Synkningen är pausad eftersom SkyStream inte startade som det skulle senast. Stäng appen, öppna den igen och försök sedan en gång till.';

  @override
  String get syncNotKept =>
      'Enheten kunde inte spara nyckeln för synkningen. Nyckelringen kan vara låst: lås upp den eller starta om enheten, och försök sedan igen.';

  @override
  String get syncKeyUnprotected =>
      'Enhetens skyddade lagring tar inte emot SkyStreams synkningsnyckel, så den sparas i appens egen inställningsfil. Den som läser filen, vilket andra program kan göra på en Mac, kan se och ändra det som dina enheter delar.';

  @override
  String get syncYourDevices => 'Dina enheter';

  @override
  String syncSynced(String when) {
    return 'Synkat $when';
  }

  @override
  String get syncThisDevice => 'Den här enheten';

  @override
  String get syncPhone => 'Mobil';

  @override
  String get syncTablet => 'Surfplatta';

  @override
  String get syncTv => 'Tv';

  @override
  String get syncComputer => 'Dator';

  @override
  String get syncAdd => 'Lägg till en enhet';

  @override
  String get syncAddLine => 'Visa en kod att skanna eller skriva in';

  @override
  String get syncPicture => 'QR-kod med koden bredvid';

  @override
  String get syncScan => 'Skanna QR-koden med den andra enheten';

  @override
  String syncOrType(String settings, String page, String enter) {
    return 'Eller öppna $settings › $page › $enter där och skriv den här koden:';
  }

  @override
  String get syncOnce => 'Fungerar en gång, under de närmaste 10 minuterna';

  @override
  String get syncRanOut => 'Koden har gått ut.';

  @override
  String syncCame(String name) {
    return 'Enheten $name är ansluten';
  }

  @override
  String get syncEnter => 'Skriv in en kod';

  @override
  String get syncEnterLine => 'Från en enhet som har dina data';

  @override
  String syncEnterHelp(String settings, String page, String add) {
    return 'Öppna $settings › $page › $add på enheten som har dina data. Skriv sedan in koden som visas där.';
  }

  @override
  String get syncConnecting => 'Ansluter… Det kan ta några sekunder.';

  @override
  String get syncCodeShort => 'En kod består av 12 bokstäver och siffror';

  @override
  String get syncCodeWrong =>
      'Koden fungerar inte, eller inte längre. Varje kod fungerar en gång, i 10 minuter: visa en ny på den andra enheten.';

  @override
  String get syncTooMany =>
      'För många försök från ditt nätverk. Vänta en timme och försök sedan igen.';

  @override
  String get syncTooManyToday =>
      'För många försök från ditt nätverk i dag. Försök igen i morgon.';

  @override
  String get syncFull =>
      'Servern har inte plats för nya enheter just nu. Försök igen en annan dag.';

  @override
  String get syncUnreachable =>
      'Servern går inte att nå. Kontrollera anslutningen eller försök igen senare. Inget har ändrats.';

  @override
  String get syncAskTitle => 'Dela med enheterna bakom den här koden?';

  @override
  String get syncAskShared =>
      'Från och med nu delar den här enheten och enheterna bakom koden historik, bokmärken, ”Sett”-markeringar, profiler, tillägg och inställningar med varandra.';

  @override
  String get syncAskHistories =>
      'Historiken här och historiken där slås ihop och går inte att skilja åt igen.';

  @override
  String syncAskProfile(String name) {
    return 'Profilen ”$name” och den första profilen där blir en och samma. Deras historik slås ihop och går inte att skilja åt igen.';
  }

  @override
  String get syncAskStays =>
      'Inloggningsuppgifter, nycklar, lösenord och nedladdningar stannar på den här enheten.';

  @override
  String get syncAskOwn =>
      'Fortsätt bara om koden visas på en av dina egna enheter och du har den enheten framför dig. Om någon har skickat koden till dig skulle den personen se vad du tittar på och kunna ändra det, och personens tillägg skulle hamna på den här enheten.';

  @override
  String get syncConnect => 'Anslut';

  @override
  String get syncJoined =>
      'Ansluten. Det som finns på dina andra enheter kommer i bakgrunden.';

  @override
  String get syncAlready => 'Den här enheten synkar redan';

  @override
  String syncAlreadyLine(String sync) {
    return 'Stäng av ”$sync” här först för att ansluta den till andra enheter.';
  }

  @override
  String get syncOffTitle => 'Stänga av synkningen?';

  @override
  String get syncOffLine =>
      'Det som finns på den här enheten blir kvar här, och de andra fortsätter utan den. Eller avsluta synkningen på alla enheter: då raderas det som finns på servern.';

  @override
  String get syncOffHere => 'Bara här';

  @override
  String get syncOffAll => 'På alla enheter';

  @override
  String get syncAddons => 'Att lägga till själv';

  @override
  String syncAddonsBody(String page, String names) {
    return 'Deras adresser kan innehålla en personlig nyckel, så de synkas inte. Lägg till dem under $page: $names';
  }

  @override
  String get backupOthersToo =>
      'Dina andra enheter som synkar med den här ändras också.';

  @override
  String backupSyncIsEasier(String sync) {
    return 'Om du vill ha dina data på en annan enhet är ”$sync” enklare: då behövs ingen fil.';
  }

  @override
  String get settingsResetEndsSync =>
      'Synkningen avslutas på den här enheten. Dina andra enheter behåller det de har.';

  @override
  String get backupUndoConfirm => 'Ångra återställningen';

  @override
  String get discordStatus => 'Discord-status';

  @override
  String get discordStatusLine =>
      'Visar för vänner på Discord vad du tittar på';

  @override
  String get forYou => 'För dig';

  @override
  String get forYouLine =>
      'En rad på Hem, utvald efter vad du tittar på och bokmärker';

  @override
  String get notInterested => 'Inte intresserad';

  @override
  String accountPageHelpOpen(String service) {
    return 'Öppna sidan för $service och ge SkyStream åtkomst där.';
  }

  @override
  String get accountPageHelpTv =>
      'Skanna QR-koden med mobilen, eller gå till adressen på valfri enhet. Ge sedan SkyStream åtkomst där.';

  @override
  String accountPageNoBrowser(String address) {
    return 'Ingen webbläsare öppnades. Gå till $address på valfri enhet.';
  }

  @override
  String get accountTmdbKeeps =>
      'Din bevakningslista och dina betyg finns kvar hos TMDB.';

  @override
  String get tmdbWatchlist => 'TMDB-bevakningslista';

  @override
  String get tmdbWatchlistAdd => 'Lägg till i TMDB-bevakningslistan';

  @override
  String get tmdbWatchlistRemove => 'Ta bort från TMDB-bevakningslistan';

  @override
  String get tmdbWatchlistEmpty =>
      'Välj ”Lägg till i TMDB-bevakningslistan” i en titels meny för att lägga till den.';

  @override
  String get tmdbRate => 'Betygsätt på TMDB';

  @override
  String get tmdbRatingRemove => 'Ta bort betyg';

  @override
  String get tmdbRatingRemoved => 'Betyget togs bort';

  @override
  String tmdbStars(int count) {
    return '$count av 10 stjärnor';
  }

  @override
  String get debridServiceNames => 'Real-Debrid, AllDebrid, TorBox';

  @override
  String get importNewsDone => 'Nu finns allt här';

  @override
  String get importNewsNotThisTime => 'Det gick inte den här gången heller';

  @override
  String get importNewsStartsAnew =>
      'SkyStream startar nu om för att visa det som följde med.';

  @override
  String get titleOfflineSaved => 'Offline · dina nedladdningar';

  @override
  String get server => 'Server';

  @override
  String get serverLineOurs =>
      'Synkning och watchpartyn går via SkyStreams server';

  @override
  String serverLineOwn(String server) {
    return 'Synkning och watchpartyn går via $server';
  }

  @override
  String get serverLineNone => 'För synkning och watchpartyn: en egen server';

  @override
  String get serverHelp =>
      'SkyStream krypterar allt innan det lämnar den här enheten. Vill du inte använda SkyStreams server kan du gratis lägga upp en egen på nätet.';

  @override
  String get serverGuide => 'Så skapar du en';

  @override
  String get serverUse => 'Använd den här servern';

  @override
  String get serverUseOurs => 'Använd SkyStreams server';

  @override
  String get serverWantsHttps =>
      'Utanför hemnätverket måste adressen börja med https://.';

  @override
  String get serverNotReached =>
      'Servern svarar inte. Kontrollera adressen och anslutningen.';

  @override
  String get serverOther =>
      'Det finns något på den här adressen, men ingen server för SkyStream.';

  @override
  String get serverUnready =>
      'Servern är inte helt färdigställd, eller så är den för gammal. Kör installationen på datorn igen.';

  @override
  String get serverMoveTitle => 'Lämna den synkning som enheten är med i?';

  @override
  String get serverMoveBody =>
      'Den här enheten börjar en ny synkning via den andra servern. Det som finns på den här enheten blir kvar. Dina andra enheter fortsätter tillsammans utan den. Lägg till dem i den nya synkningen efteråt.';

  @override
  String syncAskServer(String server) {
    return 'De andra enheternas synkning går via servern $server, inte via SkyStreams. Den här enheten använder då också den servern, även för watchpartyn.';
  }

  @override
  String get syncAskServerOurs =>
      'De andra enheternas synkning går via SkyStreams server. Den här enheten använder då den igen, även för watchpartyn.';

  @override
  String syncOtherServer(String server) {
    return 'Om din andra enhet använder en annan server väljer du först samma server här under ”$server”.';
  }

  @override
  String syncAddServer(String row, String server) {
    return 'Om du skriver in koden anger du först den här servern där under ”$row”: $server';
  }

  @override
  String partyAskTitle(String server) {
    return 'Anslut till $server?';
  }

  @override
  String get partyAskBody =>
      'Det här watchpartyt går inte via SkyStreams server, utan via en som någon driver själv. Den som driver den ser din internetadress och när du är med, men inga titlar, namn eller meddelanden. Fortsätt bara om du vet vem som bjöd in dig.';

  @override
  String partyOn(String server) {
    return 'Det här watchpartyt går via servern $server.';
  }

  @override
  String get partyInviteLine =>
      'Skicka inbjudan till de andra eller låt dem skanna bilden. Koden räcker inte ensam.';

  @override
  String get partyInviteCopy => 'Kopiera inbjudan';

  @override
  String partyInvitationLink(String title, String link) {
    return 'Titta på ”$title” med mig i SkyStream. Öppna den här länken, eller öppna Inställningar i SkyStream, välj ”Gå med via kod” och klistra in den där: $link';
  }

  @override
  String get partyPasteInvitation =>
      'Om det går via en egen server klistrar du in hela inbjudan här.';

  @override
  String get partyTryOurs => 'Sök på SkyStreams server';

  @override
  String get titleDownloadOnMobileData => 'Du använder mobildata.';
}
