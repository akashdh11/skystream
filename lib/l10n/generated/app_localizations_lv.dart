// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Latvian (`lv`).
class AppLocalizationsLv extends AppLocalizations {
  AppLocalizationsLv([String locale = 'lv']) : super(locale);

  @override
  String get appTitle => 'SkyStream';

  @override
  String get languageName => 'Latviešu';

  @override
  String get home => 'Sākums';

  @override
  String get search => 'Meklēt';

  @override
  String get explore => 'Izpētīt';

  @override
  String get exploreAnime => 'Pārlūkot anime';

  @override
  String get library => 'Bibliotēka';

  @override
  String get settings => 'Iestatījumi';

  @override
  String get extensions => 'Paplašinājumi';

  @override
  String get retry => 'Mēģināt vēlreiz';

  @override
  String get factoryReset => 'Pilnīga atiestatīšana';

  @override
  String get startupError => 'Startēšanas kļūda';

  @override
  String get general => 'Vispārīgi';

  @override
  String get recordWatchHistory => 'Ierakstīt skatīšanās vēsturi';

  @override
  String get fullScreenMode => 'Pilnekrāna režīms';

  @override
  String get defaultHomeScreen => 'Noklusējuma sākuma ekrāns';

  @override
  String get player => 'Atskaņotājs';

  @override
  String get defaultPlayer => 'Noklusējuma atskaņotājs';

  @override
  String get leftGesture => 'Kreisais žests';

  @override
  String get rightGesture => 'Labais žests';

  @override
  String get doubleTapToSeek => 'Dubultskāriens, lai pārtītu';

  @override
  String get swipeToSeek => 'Pārvilkt, lai pārtītu';

  @override
  String get seekDuration => 'Pārtīšanas ilgums';

  @override
  String get defaultResizeMode => 'Noklusējuma izmēru maiņas režīms';

  @override
  String get hardwareDecoding => 'Aparatūras dekodēšana';

  @override
  String get network => 'Tīkls';

  @override
  String get dnsOverHttps => 'DNS caur HTTPS';

  @override
  String get dohProvider => 'DoH pakalpojumu sniedzējs';

  @override
  String get githubProxy => 'GitHub starpniekserveris';

  @override
  String get githubProxySubtitle =>
      'Novirzīt paplašinājumu lejupielādes caur jsDelivr, lai apietu interneta pakalpojumu sniedzēja bloķēšanu.';

  @override
  String get manageExtensions => 'Pārvaldīt paplašinājumus';

  @override
  String get resetDataKeepExtensions =>
      'Atiestatīt datus (saglabāt paplašinājumus)';

  @override
  String get developer => 'Izstrādātājs';

  @override
  String get developerOptions => 'Izstrādātāja opcijas';

  @override
  String get about => 'Par lietotni';

  @override
  String get version => 'Versija';

  @override
  String get openSourceLicences => 'Atvērtā pirmkoda licences';

  @override
  String get openSourceLicencesSubtitle =>
      'SkyStream ir brīvā programmatūra ar GNU GPL v3 licenci';

  @override
  String get appLegalese =>
      'Autortiesības © 2025–2026 SkyStream līdzautori.\nSkyStream ir brīvā programmatūra: to var izplatīt un pārveidot saskaņā ar GNU General Public License 3. versijas noteikumiem. Tai NAV NEKĀDAS GARANTIJAS. Pirmkods ir pieejams vietnē github.com/akashdh11/skystream.';

  @override
  String get enabled => 'Iespējots';

  @override
  String get disabled => 'Atspējots';

  @override
  String get discord => 'Discord';

  @override
  String get discordSubtitle => 'Pievienojieties mūsu serverim';

  @override
  String get telegram => 'Telegram';

  @override
  String get telegramSubtitle => 'Pievienojieties mūsu kanālam';

  @override
  String developedBy(String name) {
    return 'Izstrādātājs: $name';
  }

  @override
  String get system => 'Sistēmas';

  @override
  String get dark => 'Tumšs';

  @override
  String get light => 'Gaišs';

  @override
  String get later => 'Vēlāk';

  @override
  String get updateNow => 'Atjaunināt tagad';

  @override
  String get save => 'Saglabāt';

  @override
  String get cancel => 'Atcelt';

  @override
  String get close => 'Aizvērt';

  @override
  String get delete => 'Dzēst';

  @override
  String get viewDetails => 'Skatīt informāciju';

  @override
  String get clearAll => 'Notīrīt visu';

  @override
  String get all => 'Visi';

  @override
  String get none => 'Neviens';

  @override
  String get confirmDownload => 'Apstiprināt lejupielādi';

  @override
  String get downloadNow => 'Lejupielādēt tagad';

  @override
  String get downloadUnavailable => 'Nav pieejams';

  @override
  String get selectAnotherSource => 'Izvēlēties citu';

  @override
  String get watchHistoryCleared => 'Skatīšanās vēsture notīrīta';

  @override
  String get downloadingUpdate => 'Lejupielādē atjauninājumu…';

  @override
  String updateAvailableTag(String tag) {
    return 'Pieejams atjauninājums: $tag';
  }

  @override
  String get selectProviderToStart =>
      'Izvēlieties pakalpojumu sniedzēju, lai sāktu';

  @override
  String get continueWatching => 'Turpināt skatīties';

  @override
  String get noInternetConnection => 'Nav interneta savienojuma';

  @override
  String get goToDownloads => 'Doties uz lejupielādēm';

  @override
  String get selectProvider => 'Izvēlēties pakalpojumu sniedzēju';

  @override
  String get searchHint => 'Meklēt filmas, seriālus…';

  @override
  String get recentSearches => 'Nesenie meklējumi';

  @override
  String removeFromSearchHistory(String query) {
    return 'Noņemt “$query” no meklēšanas vēstures';
  }

  @override
  String get noResultsFound => 'Nekas netika atrasts.';

  @override
  String get popularMovies => 'Populāras filmas';

  @override
  String get popularTVShows => 'Populāri seriāli';

  @override
  String get newMovies => 'Jaunas filmas';

  @override
  String get newTVShows => 'Jauni seriāli';

  @override
  String get featuredMovies => 'Iesaka filmas';

  @override
  String get featuredTVShows => 'Iesaka seriālus';

  @override
  String get downloads => 'Lejupielādes';

  @override
  String get bookmarks => 'Grāmatzīmes';

  @override
  String get noDownloadsYet => 'Vēl nav lejupielāžu';

  @override
  String get deleteAll => 'Dzēst visu';

  @override
  String get completed => 'Pabeigts';

  @override
  String get statusFinished => 'Pabeigts';

  @override
  String get statusFailed => 'Neizdevās';

  @override
  String get statusCanceled => 'Atcelts';

  @override
  String get statusPaused => 'Pauzēts';

  @override
  String get language => 'Valoda';

  @override
  String get english => 'Angļu';

  @override
  String get hindi => 'Hindi';

  @override
  String get kannada => 'Kannadu';

  @override
  String get unknown => 'Nezināms';

  @override
  String get on => 'Ieslēgts';

  @override
  String get off => 'Izslēgts';

  @override
  String get resetDataSubtitle =>
      'Notīrīt iestatījumus, grāmatzīmes un vēsturi, saglabāt paplašinājumus';

  @override
  String get factoryResetSubtitle =>
      'Dzēst visus datus, iestatījumus un paplašinājumus';

  @override
  String get developerOptionsSubtitle =>
      'Atkļūdošanas rīki un lokālā atskaņošana';

  @override
  String get loading => 'Ielādē…';

  @override
  String get sec => 'sek.';

  @override
  String get min => 'min.';

  @override
  String playerRewindSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Atpakaļ par $count sekundēm',
      one: 'Atpakaļ par $count sekundi',
      zero: 'Atpakaļ par $count sekundēm',
    );
    return '$_temp0';
  }

  @override
  String playerForwardSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Uz priekšu par $count sekundēm',
      one: 'Uz priekšu par $count sekundi',
      zero: 'Uz priekšu par $count sekundēm',
    );
    return '$_temp0';
  }

  @override
  String get builtInPlayer => 'Iebūvētais atskaņotājs';

  @override
  String get customNotSet => 'Pielāgots (nav iestatīts)';

  @override
  String get left => 'kreiso';

  @override
  String get right => 'labo';

  @override
  String size(int size) {
    return 'Izmērs: $size';
  }

  @override
  String get background => 'Fons';

  @override
  String get customDohUrlLabel => 'Pielāgota DoH URL';

  @override
  String get enterCustomDohUrl => 'Ievadiet savu DoH URL';

  @override
  String get resetDataDialogTitle => 'Atiestatīt datus?';

  @override
  String get resetDataDialogContent =>
      'Tiks notīrīti iestatījumi, grāmatzīmes un vēsture. Instalētie paplašinājumi NETIKS dzēsti.';

  @override
  String get factoryResetDialogTitle => 'Pilnīga atiestatīšana?';

  @override
  String get factoryResetDialogContent =>
      'Tiks dzēsts VISS: grāmatzīmes, vēsture, iestatījumi un VISI paplašinājumi. To nevar atsaukt.';

  @override
  String get synopsis => 'Sinopsis';

  @override
  String get noDescription => 'Apraksts nav pieejams.';

  @override
  String get videoAlreadyDownloadedPrompt =>
      'Šis video jau ir lejupielādēts. Ko vēlaties darīt?';

  @override
  String get playNow => 'Atskaņot tūlīt';

  @override
  String get upNext => 'Tālāk';

  @override
  String get no => 'Nē';

  @override
  String get downloadPaused => 'Lejupielāde pauzēta';

  @override
  String get downloading => 'Lejupielādē';

  @override
  String get speed => 'Ātrums';

  @override
  String get remaining => 'Atlicis';

  @override
  String get resume => 'Atsākt';

  @override
  String get pause => 'Pauzēt';

  @override
  String get subtitles => 'Subtitri';

  @override
  String get options => 'Opcijas';

  @override
  String get noSubtitlesFound => 'Netika atrasti subtitri';

  @override
  String get playbackSpeed => 'Atskaņošanas ātrums';

  @override
  String get resetDelay => 'Atiestatīt kavēšanos';

  @override
  String get resetToDefault => 'Atjaunot noklusējumu';

  @override
  String get fontSize => 'Fonta izmērs';

  @override
  String get textColor => 'Teksta krāsa';

  @override
  String get backgroundColor => 'Fona krāsa';

  @override
  String get searchSubtitleNameHint => 'Subtitru nosaukums…';

  @override
  String removeRepoConfirm(String repoName) {
    return 'Vai noņemt $repoName?';
  }

  @override
  String get addRepository => 'Pievienot krātuvi';

  @override
  String get installed => 'Instalēts';

  @override
  String get repositories => 'Repozitoriji';

  @override
  String get install => 'Instalēt';

  @override
  String installFromThisRepositoryTitle(String pluginName) {
    return 'Vai instalēt $pluginName no šī repozitorija?';
  }

  @override
  String installFromThisRepositoryMessage(
    String source,
    String version,
    String repoName,
  ) {
    return 'Jūsu kopija ir no adreses $source. Tās vietā tiks instalēta versija $version no repozitorija $repoName, un turpmāk atjauninājumi būs tikai no repozitorija $repoName.';
  }

  @override
  String get error => 'Kļūda';

  @override
  String get ok => 'Labi';

  @override
  String get movies => 'Filmas';

  @override
  String get series => 'Seriāli';

  @override
  String get anime => 'Anime';

  @override
  String get liveStreams => 'Tiešraides TV';

  @override
  String get debug => 'DEBUG';

  @override
  String get startOver => 'Sākt no jauna';

  @override
  String get goBack => 'Atpakaļ';

  @override
  String get restartApp => 'Restartēt lietotni';

  @override
  String get resolving => 'Atrisina…';

  @override
  String get downloaded => 'Lejupielādēts';

  @override
  String get download => 'Lejupielādēt';

  @override
  String get streamUrl => 'Straumēšanas URL';

  @override
  String get play => 'Atskaņot';

  @override
  String pausedAt(String time) {
    return 'Pauzēts $time';
  }

  @override
  String get confirmClearHistory => 'Notīrīt visu vēsturi?';

  @override
  String seasonWithNumber(Object number) {
    return '$number. sezona';
  }

  @override
  String get starting => 'Startēšana…';

  @override
  String percentWatched(int percent) {
    return '$percent% noskatīts';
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
  String get debugTools => 'Atkļūdošanas rīki';

  @override
  String get playLocalVideo => 'Lokāls video';

  @override
  String get playLocalVideoSubtitle => 'Atskaņot failu no ierīces';

  @override
  String get streamUrlSubtitle => 'Atskaņot no URL';

  @override
  String get streamTorrent => 'Straumēt torrentu';

  @override
  String get streamTorrentSubtitle => 'Izvēlēties torrenta failu';

  @override
  String get enterVideoUrlHint => 'Video URL';

  @override
  String get networkStream => 'Tīkla straume';

  @override
  String removedFromHistory(String title) {
    return 'Noņemts no vēstures: $title';
  }

  @override
  String get custom => 'Pielāgots';

  @override
  String get removeFromHistory => 'Noņemt no vēstures';

  @override
  String get live => 'TIEŠRAIDE';

  @override
  String get volume => 'Skaļums';

  @override
  String get decrease => 'Samazināt';

  @override
  String get increase => 'Palielināt';

  @override
  String get brightness => 'Spilgtums';

  @override
  String get fit => 'Ietilpināt';

  @override
  String get zoom => 'Tuvināt';

  @override
  String get stretch => 'Izstiept';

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
    return 'Avots priekš $playerName';
  }

  @override
  String get goToExtensions => 'Doties uz paplašinājumiem';

  @override
  String get availableSources => 'Pieejamie avoti';

  @override
  String get seasons => 'Sezonas';

  @override
  String get episodes => 'Sērijas';

  @override
  String get selectSourceToPlay =>
      'Lai atskaņotu, izvēlieties avotu sadaļā “Pieejamie avoti”.';

  @override
  String episodeCountOnly(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString sērijas',
      one: '$countString sērija',
    );
    return '$_temp0';
  }

  @override
  String get noEpisodesFound => 'Sērijas nav atrastas';

  @override
  String get local => 'Lokāls';

  @override
  String get remote => 'Attāls';

  @override
  String get torrent => 'Torrents';

  @override
  String get unlock => 'Atbloķēt';

  @override
  String get lock => 'Bloķēt';

  @override
  String get sources => 'Avoti';

  @override
  String get tracks => 'Celiņi';

  @override
  String get content => 'Saturs';

  @override
  String get stats => 'Statistika';

  @override
  String get resize => 'Izmērs';

  @override
  String get next => 'Nākamais';

  @override
  String get previous => 'Iepriekšējais';

  @override
  String get pip => 'PiP';

  @override
  String get rotate => 'Pagriezt';

  @override
  String get windowed => 'Logā';

  @override
  String get fullscreen => 'Pilnekrāna';

  @override
  String get movieDetails => 'Sīkāka informācija';

  @override
  String get showDetails => 'Informācija par seriālu';

  @override
  String get tagline => 'Slogans';

  @override
  String get status => 'Statuss';

  @override
  String get releaseDate => 'Izdošanas datums';

  @override
  String get firstAirDate => 'Pirmā raide';

  @override
  String get originalLanguage => 'Oriģinālvaloda';

  @override
  String get originCountry => 'Izcelsmes valsts';

  @override
  String get budgetLabel => 'Budžets';

  @override
  String get revenueLabel => 'Ienākumi';

  @override
  String get paused => 'Pauzēts';

  @override
  String get watched => 'Noskatīts';

  @override
  String get watching => 'Skatās';

  @override
  String get lastWatched => 'Pēdējo reizi';

  @override
  String get movie => 'Filma';

  @override
  String get director => 'Režisors';

  @override
  String get creator => 'Autors';

  @override
  String get showMore => 'Lasīt vairāk';

  @override
  String get showLess => 'Mazāk';

  @override
  String get viewAll => 'Skatīt visu';

  @override
  String get serverError => 'Servera kļūda.';

  @override
  String get generalError => 'Kļūda.';

  @override
  String get skip => 'Izlaist';

  @override
  String get skipIntro => 'Izlaist ievadu';

  @override
  String get skipOutro => 'Izlaist noslēgumu';

  @override
  String get skipRecap => 'Izlaist kopsavilkumu';

  @override
  String get goLive => 'Tiešraide';

  @override
  String get dismiss => 'Aizvērt';

  @override
  String get trying => 'Mēģina';

  @override
  String get failed => 'Neizdevās';

  @override
  String get selected => 'Izvēlēts';

  @override
  String get playing => 'Atskaņo';

  @override
  String get pending => 'Gaidāms';

  @override
  String get openSubtitles => 'OpenSubtitles';

  @override
  String get subDl => 'SubDL';

  @override
  String get subSource => 'SubSource';

  @override
  String get unmeteredQualityPreference =>
      'Wi-Fi un vadu tīkla kvalitātes preference';

  @override
  String get mobileQualityPreference => 'Mobilo datu kvalitātes preference';

  @override
  String get anyNoPreference => 'Jebkura (bez preferences)';

  @override
  String get accounts => 'Konti';

  @override
  String get connectionFailed => 'Savienojums neizdevās';

  @override
  String get username => 'Lietotājvārds';

  @override
  String get password => 'Parole';

  @override
  String get apiKey => 'API atslēga';

  @override
  String get email => 'E-pasts';

  @override
  String get openSubtitlesAuthSubtitle =>
      'Ievadiet sava konta datus, lai iegūtu lielākus limitus un subtitrus bez reklāmām.';

  @override
  String get subDlAuthSubtitle =>
      'Ievadiet savu SubDL API atslēgu vai iegūstiet to, izmantojot tālāk norādītos konta datus.';

  @override
  String get subSourceAuthSubtitle =>
      'SubSource darbojas uzreiz, taču varat pievienot savu oficiālo API atslēgu, kas aizstās noklusējuma atslēgu un uzlabos uzticamību.';

  @override
  String get qualityNotGuaranteed =>
      'Kvalitāte nav garantēta. Avoti tiek kārtoti pēc šīs preferences, un avots ar vairākām kvalitātēm tiek atskaņots šajā vai tuvākajā zemākajā kvalitātē. Atskaņošana ir atkarīga no tā, ko pakalpojumu sniedzējs faktiski piedāvā.';

  @override
  String get keepSourcesOriginalOrder => 'Saglabāt avotu sākotnējo secību';

  @override
  String get openLink => 'Atvērt saiti';

  @override
  String get diagnostics => 'Diagnostika';

  @override
  String get viewLogs => 'Skatīt žurnālus';

  @override
  String get viewLogsSubtitle => 'Skatīt lietotnes darbību un kļūdas';

  @override
  String get clearCache => 'Notīrīt attēlu un video kešatmiņu';

  @override
  String get clearCacheSubtitle =>
      'Atbrīvos vietu, ko aizņem kešatmiņā saglabātie attēli un video';

  @override
  String get clearCacheDialogTitle => 'Vai notīrīt kešatmiņu?';

  @override
  String get clearCacheDialogContent =>
      'Tiks dzēsti kešatmiņā saglabātie attēli un video faili. Lejupielādes, iestatījumi, vēsture un paplašinājumi paliks.';

  @override
  String get clearCacheNow => 'Notīrīt kešatmiņu';

  @override
  String get cacheCleared => 'Kešatmiņa notīrīta';

  @override
  String get calculating => 'Notiek aprēķināšana…';

  @override
  String get playerControls => 'Atskaņotāja vadīklas';

  @override
  String get playerControlsSubtitle =>
      'Rādīt vai paslēpt atskaņotāja vadības pogas';

  @override
  String get showPip => 'Poga “Attēls attēlā”';

  @override
  String get showResize => 'Izmēra poga';

  @override
  String get showRotate => 'Pagriešanas poga';

  @override
  String get showPlaybackSpeed => 'Atskaņošanas ātruma poga';

  @override
  String get showVolume => 'Skaļuma poga';

  @override
  String get showEpisodeNavigation => 'Iepriekšējās / nākamās sērijas pogas';

  @override
  String get playerNothingToPlay => 'Nav ko atskaņot.';

  @override
  String playerCouldNotLoadSources(String error) {
    return 'Neizdevās ielādēt avotus: $error';
  }

  @override
  String get playerResolutionCancelled => 'Atcelts.';

  @override
  String get playerNoStreamsFound => 'Avoti nav atrasti.';

  @override
  String get playerDrmWidevine =>
      'Šis avots izmanto Widevine DRM. Tam nepieciešams licences modulis, kura šim atskaņotājam nav.';

  @override
  String get playerDrmPlayReady =>
      'Šis avots izmanto PlayReady DRM. Tam nepieciešams licences modulis, kura šim atskaņotājam nav.';

  @override
  String get playerDrmLicenceServer =>
      'Šim avotam nepieciešama atšifrēšanas atslēga no licences servera, taču izmantojamu atslēgu serveris nesniedza.';

  @override
  String get playerDrmUnknown =>
      'Šis avots ir šifrēts, un izmantojama atšifrēšanas atslēga netika sniegta.';

  @override
  String playerPlaybackFailed(String error) {
    return 'Atskaņošana neizdevās: $error';
  }

  @override
  String playerNoSourcesPlayable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Neizdevās atskaņot nevienu no $count avotiem.',
      one: 'Neizdevās atskaņot $count avotu.',
      zero: 'Neizdevās atskaņot nevienu no $count avotiem.',
    );
    return '$_temp0';
  }

  @override
  String playerNoSourcesPlayableWithReason(int count, String reason) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Neizdevās atskaņot nevienu no $count avotiem – $reason',
      one: 'Neizdevās atskaņot $count avotu – $reason',
      zero: 'Neizdevās atskaņot nevienu no $count avotiem – $reason',
    );
    return '$_temp0';
  }

  @override
  String get playerPreparingTorrent => 'Notiek torrenta sagatavošana…';

  @override
  String playerTorrentPeers(
    int connected,
    int total,
    String speed,
    String loaded,
  ) {
    return 'Koplietotāji: $connected/$total · $speed · lejupielādēts: $loaded';
  }

  @override
  String get playerReasonTorrentNotPrepared => 'torrentu neizdevās sagatavot';

  @override
  String get playerReasonNoPlayableAddress => 'avotam nav atskaņojamas adreses';

  @override
  String get playerReasonLiveFeedDropped =>
      'tiešraides straume vairākkārt pārtrūka';

  @override
  String get playerReasonStreamEndedEarly => 'video beidzās pārāk agri';

  @override
  String get playerReasonPlaybackError => 'atskaņošanas kļūda';

  @override
  String get playerReasonSourceStoppedResponding => 'avots pārstāja atbildēt';

  @override
  String get playerReasonSourceNeverStarted =>
      'avota atskaņošana tā arī nesākās';

  @override
  String get playerReasonNetworkDropped => 'pārtrūka tīkla savienojums';

  @override
  String get playerSourceReachable => 'Sasniedzams';

  @override
  String get playerReasonStreamEndedBeforePlaying =>
      'video beidzās, pirms sākās atskaņošana';

  @override
  String playerFinished(String title) {
    return 'Noskatīts līdz galam: $title';
  }

  @override
  String get playerReconnecting => 'Notiek savienojuma atjaunošana…';

  @override
  String get playerWaitingForNetwork => 'Tiek gaidīts tīkls…';

  @override
  String get torrentStats => 'Torrenta statistika';

  @override
  String get original => 'Oriģināls';

  @override
  String playerTrackNumber(int id) {
    return '$id. celiņš';
  }

  @override
  String get subtitleDelay => 'Subtitru kavēšanās';

  @override
  String get playerSourceRestoredPrevious =>
      'Šo avotu neizdevās atskaņot. Atjaunots iepriekšējais avots.';

  @override
  String get playerTorrentFileNotReady =>
      'Šis fails vēl nav gatavs atskaņošanai.';

  @override
  String get torrentFiles => 'Torrenta faili';

  @override
  String get audio => 'Audio';

  @override
  String get noAudioTracksReported => 'Nav norādīts neviens audio celiņš';

  @override
  String get loadSubtitleFile => 'Ielādēt subtitru failu';

  @override
  String get searchSubtitlesOnline => 'Meklēt tiešsaistē';

  @override
  String get subtitleLanguage => 'Subtitru valoda';

  @override
  String subtitleSearchFailed(String error) {
    return 'Meklēšana neizdevās: $error';
  }

  @override
  String get subtitleSearchPrompt =>
      'Meklējiet nosaukumu, lai atrastu tam subtitrus.';

  @override
  String get noSubtitlesFoundTryAnother =>
      'Subtitri nav atrasti. Izmēģiniet citu nosaukumu vai valodu vai pārbaudiet savienojumu.';

  @override
  String get seedsPeers => 'Devēji / koplietotāji';

  @override
  String get subtitleAppearanceNote =>
      'Izmaiņas ir redzamas uzreiz. Video atskaņošanas laikā izskatu var mainīt arī atskaņotāja cilnē “Subtitri”, atverot “Subtitru stils”.';

  @override
  String get textSize => 'Teksta izmērs';

  @override
  String get subtitleTextColour => 'Teksta krāsa';

  @override
  String get resetSubtitleAppearance => 'Atiestatīt subtitru izskatu';

  @override
  String get resetSubtitleAppearanceSubtitle =>
      'Atjaunos baltu tekstu un izmēru 22';

  @override
  String get subtitlePreviewSample => 'Glāžšķūņa rūķīši ļoti mēģina čiepstēt';

  @override
  String get colorWhite => 'Balta';

  @override
  String get colorYellow => 'Dzeltena';

  @override
  String get colorCyan => 'Ciānzila';

  @override
  String get colorGreen => 'Zaļa';

  @override
  String get colorMagenta => 'Fuksīnsarkana';

  @override
  String get colorRed => 'Sarkana';

  @override
  String get colorBlack => 'Melna';

  @override
  String get colorDarkGrey => 'Tumši pelēka';

  @override
  String get subtitleStyle => 'Subtitru stils';

  @override
  String get subtitleBackgroundOpacity => 'Fona necaurredzamība';

  @override
  String get subtitleOutline => 'Kontūra';

  @override
  String get subtitleOutlineNone => 'Nav';

  @override
  String get subtitleOutlineThin => 'Plāna';

  @override
  String get subtitleOutlineNormal => 'Parasta';

  @override
  String get subtitleOutlineThick => 'Bieza';

  @override
  String get subtitlePosition => 'Novietojums';

  @override
  String get subtitlePositionBottom => 'Apakšā';

  @override
  String subtitlePositionRaised(int percent) {
    return '+$percent%';
  }

  @override
  String get subtitleBold => 'Treknraksts';

  @override
  String get subtitleFont => 'Fonts';

  @override
  String get subtitleFontDefault => 'Noklusējuma';

  @override
  String get subtitleFontSerif => 'Ar serifiem';

  @override
  String get subtitleFontMonospace => 'Fiksēta platuma';

  @override
  String get subtitleTextOpacity => 'Teksta necaurredzamība';

  @override
  String subtitlePercent(int percent) {
    return '$percent%';
  }

  @override
  String get subtitleEncoding => 'Kodējums';

  @override
  String get subtitleEncodingAuto => 'Automātiski';

  @override
  String get subtitleEncodingCentralEuropean => 'Centrāleiropas';

  @override
  String get subtitleEncodingCyrillic => 'Kirilica';

  @override
  String get subtitleEncodingWestern => 'Rietumeiropas';

  @override
  String get subtitleEncodingGreek => 'Grieķu';

  @override
  String get subtitleEncodingTurkish => 'Turku';

  @override
  String get subtitleEncodingHebrew => 'Ivrita';

  @override
  String get subtitleEncodingArabic => 'Arābu';

  @override
  String get subtitleEncodingBaltic => 'Baltijas';

  @override
  String get subtitleEncodingVietnamese => 'Vjetnamiešu';

  @override
  String get stepperDecrease => 'Samazināt';

  @override
  String get stepperIncrease => 'Palielināt';

  @override
  String get playerNowPlaying => 'Pašlaik tiek atskaņots';

  @override
  String get playerQualityFilterDropped =>
      'Neviens avots neatbilda jūsu kvalitātes preferencei, tāpēc sarakstā ir visi avoti.';

  @override
  String playerSeeders(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count devēji',
      one: '$count devējs',
      zero: '$count devēju',
    );
    return '$_temp0';
  }

  @override
  String get playerFiles => 'Faili';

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
  String get audioDelay => 'Audio kavēšanās';

  @override
  String get subtitleSearchTitleFallback =>
      'Pēc šī nosaukuma ID nekas netika atrasts. Tiek rādīti rezultāti pēc nosaukuma.';

  @override
  String get subtitleSearchSeasonFallback =>
      'Šai sērijai subtitru nav. Šie ir visai sezonai, tāpēc pārbaudiet sērijas numuru faila nosaukumā.';

  @override
  String get sourcesSearching => 'Meklē skrāperos…';

  @override
  String get sourcesEmptyFiltered =>
      'Neviens avots neatbilst pašreizējiem filtriem.';

  @override
  String get sourcesEmptyAllFailed =>
      'Visi skrāperi neizdevās. Pārbaudiet savienojumu vai atjauniniet tos.';

  @override
  String sourcesEmptySomeFailed(int failed, int total) {
    return 'Avoti nav atrasti. Skrāperi ar kļūdu: $failed no $total.';
  }

  @override
  String get sourcesEmptyNothingFound =>
      'Nevienam no jūsu skrāperiem nav šī nosaukuma.';

  @override
  String get subtitleDefault => 'Subtitri pēc noklusējuma';

  @override
  String get subtitleDefaultAuto => 'Automātiski';

  @override
  String get subtitleDefaultAutoDetail =>
      'Video sākas ar avota izvēlētajiem subtitriem. Ja avots piedāvā subtitrus jūsu valodā, priekšroka ir tiem.';

  @override
  String get subtitleDefaultOffDetail =>
      'Video sākas bez subtitriem. Tos joprojām var ieslēgt atskaņotāja izvēlnē “Subtitri”.';

  @override
  String get audioLanguage => 'Audio valoda';

  @override
  String get audioLanguageAuto => 'Automātiski';

  @override
  String get audioLanguageAutoDetail =>
      'Video sākas ar avota izvēlēto audio celiņu.';

  @override
  String get networkBuffer => 'Tīkla buferis';

  @override
  String playerGettingLinks(String plugin) {
    return 'Notiek avotu ieguve: $plugin…';
  }

  @override
  String get playerSourceChecking => 'Notiek pārbaude…';

  @override
  String get playerSourceOpening => 'Notiek atvēršana…';

  @override
  String get playerSourceNotChecked => 'Nav pārbaudīts';

  @override
  String get playerReasonNoAnswer => 'saite neatbildēja';

  @override
  String get playerSourceUnplayable => 'Nav atskaņojams';

  @override
  String get playerSourceCannotSeek => 'Nevar pārtīt';

  @override
  String get playerSourceNotVideo => 'Tas nav video';

  @override
  String get nuvioPlugins => 'Nuvio spraudņi';

  @override
  String get stremioAddons => 'Stremio papildinājumi';

  @override
  String get addonSourcesSearchTooltip => 'Meklēt starp avotiem';

  @override
  String get addonSourcesCloseSearchTooltip => 'Aizvērt meklēšanu';

  @override
  String get addonSourcesSearchHint => 'Papildinājums, sniedzējs, kvalitāte…';

  @override
  String get cloudStream => 'CloudStream';

  @override
  String get searchTagSkyStream => 'SkyStream';

  @override
  String get searchTagStremio => 'Stremio';

  @override
  String get searchTagNuvio => 'Nuvio';

  @override
  String get cloudStreamExtensions => 'CloudStream paplašinājumi';

  @override
  String get cloudStreamExtensionsSubtitle =>
      'Instalēt un pārvaldīt CloudStream (.cs3) paplašinājumus';

  @override
  String get cloudStreamOn =>
      'Instalēto paplašinājumu pakalpojumu sniedzēji ir redzami sākuma ekrānā, meklēšanā un pakalpojumu sniedzēju sarakstā.';

  @override
  String get cloudStreamOff =>
      'Izslēgts: CloudStream paplašinājumi netiek ielādēti, un to pakalpojumu sniedzēji visur ir paslēpti. Nekas netiek atinstalēts.';

  @override
  String cloudStreamUpdatesAvailable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Pieejami $count atjauninājumi',
      one: 'Pieejams $count atjauninājums',
      zero: 'Pieejami $count atjauninājumi',
    );
    return '$_temp0';
  }

  @override
  String get cloudStreamRemove => 'Noņemt';

  @override
  String cloudStreamProviders(String names) {
    return 'Pakalpojumu sniedzēji: $names';
  }

  @override
  String get cloudStreamUpdate => 'Atjaunināt';

  @override
  String cloudStreamUninstalled(String name) {
    return 'Noņemts: $name';
  }

  @override
  String get clearanceVerify => 'Verificēt';

  @override
  String checksCheckingAll(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Notiek automātiska verifikācija $count vietnēs…',
      one: 'Notiek automātiska verifikācija $count vietnē…',
      zero: 'Notiek automātiska verifikācija $count vietnēs…',
    );
    return '$_temp0';
  }

  @override
  String checksNeedYou(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count vietnes gaida jūsu rīcību',
      one: '$count vietne gaida jūsu rīcību',
      zero: '$count vietnes gaida jūsu rīcību',
    );
    return '$_temp0';
  }

  @override
  String checksCleared(int count) {
    return 'verificētas: $count';
  }

  @override
  String checksChecking(int count) {
    return 'tiek verificētas: $count';
  }

  @override
  String checksFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'neizdevās verificēt: $count',
      one: 'neizdevās verificēt: $count',
      zero: 'neizdevās verificēt: $count',
    );
    return '$_temp0';
  }

  @override
  String checksOpening(String site) {
    return 'Tiek atvērta vietnes $site verifikācija…';
  }

  @override
  String get checksVerifyAll => 'Verificēt visas';

  @override
  String get checksShow => 'Rādīt vietnes';

  @override
  String get checksHide => 'Paslēpt vietnes';

  @override
  String get checkStateNeedsYou => 'Jums jāveic ātra verifikācija';

  @override
  String get checkStateCleared => 'Verificēta';

  @override
  String get checkStateSearchingAgain =>
      'Verificēta · notiek atkārtota meklēšana…';

  @override
  String get checkStateUnreachable => 'Vietne neatbild';

  @override
  String get checkStateBlocked => 'Vietne bloķē piekļuvi; mēģiniet bez VPN';

  @override
  String checkStateSentElsewhere(String host) {
    return 'Pārlūks tiek novirzīts uz $host; iespējams, paplašinājums jāatjaunina';
  }

  @override
  String get checkStateStillNotCleared => 'Verifikācija joprojām nav pabeigta';

  @override
  String get checkStateOutdated =>
      'Lai izietu verifikāciju šajā vietnē, atjauniniet Android System WebView';

  @override
  String get checkStateTooOld =>
      'Šīs ierīces pārlūks ir pārāk vecs verifikācijai šajā vietnē';

  @override
  String get checkStateIneffective =>
      'Verifikācija izdevās, taču šī vietne joprojām noraida lietotni SkyStream. Mēģiniet vēlreiz pēc dažām minūtēm.';

  @override
  String get checkStateKeepsAsking =>
      'Šī vietne atkārtoti prasa verifikāciju. Mēģiniet vēlāk vai bez VPN.';

  @override
  String get checkUpdateWebView => 'Atjaunināt';

  @override
  String get checkAskAgain => 'Jautāt vēlreiz';

  @override
  String get checkQuietNote => 'Netiks atvērta automātiski';

  @override
  String checkMovedFrom(String site) {
    return 'iepriekš: $site';
  }

  @override
  String get checkCloudStreamExtension => 'CloudStream paplašinājums';

  @override
  String checkLineChecking(String site, int seconds) {
    return 'Automātiska verifikācija vietnē $site… $seconds s';
  }

  @override
  String checkLineNeedsYou(String site) {
    return 'Vietnei $site nepieciešama ātra verifikācija';
  }

  @override
  String get extensionSheetCantShow =>
      'Šo daļu lietotnē SkyStream vēl nevar parādīt.';

  @override
  String get extensionSheetClose => 'Aizvērt';

  @override
  String get extensionSheetForceClose => 'Aizvērt piespiedu kārtā';

  @override
  String get extensionSheetMore => 'Vairāk';

  @override
  String extensionSheetError(String error) {
    return 'Paplašinājuma kļūda: $error';
  }

  @override
  String get extensionSheetFieldHint => 'Rakstiet šeit';

  @override
  String get extensionCopied => 'Nokopēts';

  @override
  String get extensionOpenLink => 'Atvērt saiti';

  @override
  String get swipeAgainToBoost =>
      'Pārvelciet augšup vēlreiz, lai pārsniegtu 100%';

  @override
  String get showStatusOngoing => 'Turpinās';

  @override
  String get showStatusCompleted => 'Pabeigts';

  @override
  String get comingSoon => 'Drīzumā';

  @override
  String episodeAirsOn(String date) {
    return 'Pārraide $date';
  }

  @override
  String seasonNumberAndName(Object number, String name) {
    return '$number. sezona: $name';
  }

  @override
  String castLine(String names) {
    return 'Lomās: $names';
  }

  @override
  String get actorRoleMain => 'Galvenā';

  @override
  String get actorRoleSupporting => 'Otrā plāna';

  @override
  String get actorRoleBackground => 'Epizodiskā';

  @override
  String get playerQuality => 'Kvalitāte';

  @override
  String get playerQualityAuto => 'Automātiski';

  @override
  String playerQualityAutoPlaying(String height) {
    return 'Automātiski · $height';
  }

  @override
  String get networkBufferAuto => 'Automātiski (ieteicams)';

  @override
  String get networkBufferAutoHint =>
      'Izmērs katram video tiek noteikts pēc tā bitu pārraides ātruma un šīs ierīces atmiņas.';

  @override
  String get devQoeLog => 'QoE žurnāls';

  @override
  String get devQoeLogSubtitle =>
      'Ieraksta atskaņošanas laikus lietotnes žurnālā';

  @override
  String get playerGoLive => 'Uz tiešraidi';

  @override
  String playerBehindLive(String time) {
    return '$time aiz tiešraides';
  }

  @override
  String devDisplayReadout(int width, int height, String ratio) {
    return 'Displejs: $width × $height dp, $ratio×';
  }

  @override
  String get windowMinimize => 'Minimizēt';

  @override
  String get windowMaximize => 'Maksimizēt';

  @override
  String get windowRestore => 'Atjaunot';

  @override
  String get windowStayOnTop => 'Vienmēr virspusē';

  @override
  String get menuWindow => 'Logs';

  @override
  String get menuStayOnTop => 'Vienmēr virspusē';

  @override
  String get menuDisableStayOnTop => 'Izslēgt “Vienmēr virspusē”';

  @override
  String get migrationTitle => 'Notiek bibliotēkas atjaunināšana';

  @override
  String get migrationBody =>
      'Tas notiek vienreiz pēc atjaunināšanas. Jūsu vēsture, grāmatzīmes, lejupielādes un iestatījumi tiek pārnesti līdzi.';

  @override
  String migrationProgress(int step, int steps) {
    return '$step. darbība no $steps';
  }

  @override
  String get migrationStalled =>
      'Pēdējās divas reizes bibliotēkas atjaunināšana netika pabeigta.';

  @override
  String get storageNewerTitle =>
      'Šī bibliotēka ir no jaunākas SkyStream versijas';

  @override
  String get storageNewerBody =>
      'Lai to atvērtu, instalējiet jaunāko SkyStream versiju. Šajā ierīcē nekas nav mainīts.';

  @override
  String get safeStartNotice =>
      'Pēc divām neveiksmīgām palaišanas reizēm SkyStream tika palaista bez paplašinājumiem.';

  @override
  String get extensionsOffThisLaunch =>
      'Šajā palaišanas reizē paplašinājumi ir izslēgti, jo lietotne netika pareizi palaista. Nākamreiz tie atkal tiks ielādēti.';

  @override
  String get checkForUpdates => 'Meklēt atjauninājumus';

  @override
  String get addAddon => 'Pievienot papildinājumu';

  @override
  String get switchOn => 'Ieslēgt';

  @override
  String get switchOff => 'Izslēgt';

  @override
  String get catalogLastCheckFailed => 'Pēdējā pārbaude neizdevās';

  @override
  String get catalogErrorNotARepository => 'Šajā adresē nav repozitorija';

  @override
  String get catalogErrorUnreachable => 'Nav atbildes';

  @override
  String get catalogErrorNeedsPerson =>
      'Vietne prasa verifikāciju: atveriet vietni un veiciet to';

  @override
  String get catalogErrorTooLarge => 'Pārāk liels apjoms ielādei';

  @override
  String get catalogErrorBadArchive =>
      'Lejupielādētais fails nav izmantojams spraudnis';

  @override
  String get catalogErrorIncompatible => 'Nedarbojas ar šo lietotnes versiju';

  @override
  String get catalogErrorAlreadyAdded => 'Jau pievienots';

  @override
  String get catalogErrorSystemOff => 'Vispirms ieslēdziet CloudStream';

  @override
  String get catalogErrorNotListed => 'Repozitorija sarakstā tā vairs nav';

  @override
  String get catalogErrorNameClash =>
      'Diviem skrāperiem ir vienāds faila nosaukums';

  @override
  String get catalogErrorUnexpected => 'Radās kļūda';

  @override
  String get repositoryGeneric => 'Repozitorijs';

  @override
  String get addonGeneric => 'Papildinājums';

  @override
  String extensionsNewRepositoriesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count jauni repozitoriji',
      one: '$count jauns repozitorijs',
      zero: '$count jaunu repozitoriju',
    );
    return '$_temp0';
  }

  @override
  String get searchNoExtensions =>
      'Pievienojiet paplašinājumus, lai tajos meklētu';

  @override
  String get searchSectionLoadFailed => 'Neizdevās ielādēt';

  @override
  String get extensionFailedTimeout => 'Atbilde aizņēma pārāk ilgu laiku';

  @override
  String get extensionFailedCheck => 'Vietne prasa verifikāciju';

  @override
  String get extensionFailedOffline => 'Neizdevās izveidot savienojumu';

  @override
  String get extensionCutShort => 'Darbība apstājās pirms atbildes';

  @override
  String get titleMissing =>
      'Šī nosaukuma paplašinājums nav instalēts vai ir izslēgts';

  @override
  String get titleExtensionFailed =>
      'Neizdevās ielādēt šī nosaukuma paplašinājumu';

  @override
  String get titleWaiting => 'Tiek gaidīta paplašinājuma ielāde';

  @override
  String get titleNotDescribed =>
      'Neviens papildinājums nesniedza informāciju par šo nosaukumu';

  @override
  String get noStreamsFound => 'Avoti nav atrasti';

  @override
  String get checkingDebrid => 'Notiek debrid pārbaude…';

  @override
  String get titleNeedsTmdbKey => 'Šim nosaukumam nepieciešama TMDB atslēga';

  @override
  String get titleTmdbKeyRefused => 'TMDB noraidīja atslēgu';

  @override
  String get titleNoDetails => 'Par šo nosaukumu nav informācijas';

  @override
  String get titleNotLinked =>
      'Šis anime nosaukums nav saistīts ar TMDB, tāpēc avotus nevar atrast';

  @override
  String get gridEmpty => 'Šeit nav ko rādīt';

  @override
  String get gridLoadFailed => 'Neizdevās ielādēt šo sarakstu';

  @override
  String get gridMoreFailed => 'Neizdevās ielādēt pārējo';

  @override
  String get gridUnavailable => 'Šis saraksts nav pieejams';

  @override
  String get chooseProvider => 'Izvēlēties pakalpojumu sniedzēju';

  @override
  String get homeFirstRunTitle =>
      'Pievienojiet pakalpojumu sniedzēju, lai sāktu skatīties';

  @override
  String get homeFirstRunBody =>
      'SkyStream neietver nekādu saturu. To nodrošina pakalpojumu sniedzēji no jūsu pievienotajiem repozitorijiem.';

  @override
  String get homeStepAddRepository => 'Pievienojiet repozitoriju';

  @override
  String get homeStepInstallProvider => 'Instalējiet pakalpojumu sniedzēju';

  @override
  String get homeSelectBody =>
      'Izvēlieties sākuma ekrānam pakalpojumu sniedzēju vai instalējiet jaunu sadaļā “Paplašinājumi”.';

  @override
  String get homeNothingTitle => 'Sākuma ekrāns ir tukšs';

  @override
  String get homeNothingBody =>
      'Šeit netiek rādīts neviens pakalpojumu sniedzējs. Izvēlieties kādu vai atrodiet ko skatīties sadaļā “Izpētīt”.';

  @override
  String get exploreTitles => 'Izpētīt saturu';

  @override
  String homeUnavailableTitle(String provider) {
    return 'Pakalpojumu sniedzējs $provider nav pieejams';
  }

  @override
  String get homeUnavailableBody =>
      'Iespējams, tas ir noņemts vai izslēgts, vai arī to neizdevās ielādēt. Sākuma ekrānam tas joprojām ir izvēlēts.';

  @override
  String homeLoadFailedTitle(String provider) {
    return 'Neizdevās ielādēt: $provider';
  }

  @override
  String get youreOffline => 'Jūs esat bezsaistē';

  @override
  String get wifiSignInTitle => 'Šajā Wi-Fi tīklā ir jāpierakstās';

  @override
  String get wifiSignInBody =>
      'Kamēr nepierakstīsieties, nekas netiks ielādēts.';

  @override
  String get wifiSignInOpen => 'Pierakstīties Wi-Fi';

  @override
  String get wifiSignInNotOpened =>
      'Neizdevās atvērt pierakstīšanās lapu. Atveriet ierīces Wi-Fi iestatījumus.';

  @override
  String homeProviderEmpty(String provider) {
    return '$provider: nav ko rādīt';
  }

  @override
  String get homeOfflineSaved => 'Bezsaistē · iepriekšējais saturs';

  @override
  String get homeUpdateFailedSaved =>
      'Neizdevās atjaunināt · iepriekšējais saturs';

  @override
  String get homeOneProviderAtATime =>
      'Sākuma ekrānā var rādīt vienu pakalpojumu sniedzēju';

  @override
  String get homeShowNothing => 'Nerādīt neko sākuma ekrānā';

  @override
  String get searchProviders => 'Meklēt pakalpojumu sniedzējus';

  @override
  String get addToBookmarks => 'Pievienot grāmatzīmēm';

  @override
  String get removeFromBookmarks => 'Noņemt no grāmatzīmēm';

  @override
  String get bookmarkAddFailed => 'Neizdevās pievienot grāmatzīmēm';

  @override
  String get moreOptions => 'Citas opcijas';

  @override
  String get keyHintEnter => 'Enter';

  @override
  String get keyHintDelete => 'Del';

  @override
  String homeSlidePosition(int number, int count) {
    return '$number no $count';
  }

  @override
  String get homePauseSlideshow => 'Pauzēt slaidrādi';

  @override
  String get homePlaySlideshow => 'Atskaņot slaidrādi';

  @override
  String get homeMoreInfo => 'Plašāka informācija';

  @override
  String get viewDetailsAction => 'Skatīt informāciju';

  @override
  String get clearWatchHistoryTitle => 'Vai notīrīt skatīšanās vēsturi?';

  @override
  String get clearWatchHistoryBody =>
      'Viss noskatītais tiks noņemts no vēstures un sadaļas “Turpināt skatīties”. Grāmatzīmes un lejupielādes paliks.';

  @override
  String homeMinutesLeft(int minutes) {
    return 'Atlicis: $minutes min';
  }

  @override
  String get homeLiveChannel => 'Tiešraides kanāls';

  @override
  String get removeFromHistoryAction => 'Noņemt no vēstures';

  @override
  String get removeFromTraktAction => 'Noņemt no Trakt';

  @override
  String get syncedFromTrakt => 'Sinhronizēts no Trakt';

  @override
  String removeFromTraktTitle(String title) {
    return 'Vai noņemt “$title” no Trakt?';
  }

  @override
  String get removeFromTraktBody =>
      'Šī nosaukuma skatīšanās progress tiks noņemts no jūsu Trakt konta visās ierīcēs, kas ar to sinhronizējas. Vēsture šajā ierīcē paliks.';

  @override
  String get syncedRemoveFailed => 'Neizdevās noņemt no Trakt';

  @override
  String searchResultsFor(String query) {
    return 'Vaicājuma “$query” rezultāti';
  }

  @override
  String get searchScopeAll => 'Visi sniedzēji';

  @override
  String searchOnlyProvider(String provider) {
    return 'Tikai $provider';
  }

  @override
  String get searchClearQuery => 'Notīrīt meklēšanu';

  @override
  String get searchChipPending => '…';

  @override
  String get searchChipNone => '· nav';

  @override
  String get searchChipFailed => 'neizdevās';

  @override
  String get searchChipFailedRetry => 'neizdevās · Mēģināt vēlreiz';

  @override
  String searchChipCutShortRetry(int count) {
    return '$count · Mēģināt vēlreiz';
  }

  @override
  String searchChipLabelResults(String provider, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count rezultāti',
      one: '$count rezultāts',
      zero: '$count rezultātu',
    );
    return '$provider, $_temp0';
  }

  @override
  String searchChipLabelSearching(String provider) {
    return '$provider, notiek meklēšana';
  }

  @override
  String searchChipLabelNone(String provider) {
    return '$provider, nekas nav atrasts';
  }

  @override
  String searchChipLabelFailed(String provider) {
    return '$provider, meklēšana neizdevās';
  }

  @override
  String searchChipLabelFailedRetry(String provider) {
    return '$provider, meklēšana neizdevās. Mēģināt vēlreiz';
  }

  @override
  String searchChipLabelCutShortRetry(String provider, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count rezultāti',
      one: '$count rezultāts',
      zero: '$count rezultātu',
    );
    return '$provider, pagaidām $_temp0. Mēģināt vēlreiz';
  }

  @override
  String searchSectionResults(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count rezultāti',
      one: '$count rezultāts',
      zero: '$count rezultātu',
    );
    return '$_temp0';
  }

  @override
  String get searchTypeLive => 'Tiešraide';

  @override
  String searchHitCaption(String type, String year) {
    return '$type · $year';
  }

  @override
  String get searchIdleTitle => 'Meklējiet pie saviem pakalpojumu sniedzējiem';

  @override
  String searchNoResultsFor(String query) {
    return 'Vaicājumam “$query” nav rezultātu';
  }

  @override
  String get searchAllProviders => 'Meklēt visur';

  @override
  String get searchFailedTitle => 'Meklēšana neizdevās';

  @override
  String get searchSuggestions => 'Ieteikumi';

  @override
  String get searchClearRecents => 'Notīrīt';

  @override
  String get searchClearRecentsTitle => 'Vai notīrīt nesenos meklējumus?';

  @override
  String get searchClearRecentsBody =>
      'Tie tiks notīrīti gan sadaļā “Meklēt”, gan sadaļas “Izpētīt” meklēšanā.';

  @override
  String searchFillSuggestion(String title) {
    return 'Ievietot “$title” meklēšanas laukā';
  }

  @override
  String get clearRecentSearches => 'Notīrīt nesenos meklējumus';

  @override
  String get searchBackClears => 'Ar pogu “Atpakaļ” meklēšana tiek notīrīta';

  @override
  String get letterGridSpace => 'Atstarpe';

  @override
  String get letterGridBackspace => 'Atpakaļatkāpe';

  @override
  String get letterGridKeyboard => 'Sistēmas tastatūra';

  @override
  String get exploreFilters => 'Filtri';

  @override
  String exploreFiltersActive(int count) {
    return 'Filtri, aktīvi: $count';
  }

  @override
  String get exploreGenre => 'Žanrs';

  @override
  String get exploreYear => 'Gads';

  @override
  String get exploreRating => 'Vērtējums';

  @override
  String get exploreTitleLanguage => 'Nosaukumu valoda';

  @override
  String get exploreAnyGenre => 'Jebkurš žanrs';

  @override
  String get exploreAnyYear => 'Jebkurš gads';

  @override
  String get exploreAnyRating => 'Jebkurš vērtējums';

  @override
  String exploreRatingAtLeast(int rating) {
    return '$rating+ zvaigznes';
  }

  @override
  String exploreLanguageChip(String language) {
    return 'Valoda: $language';
  }

  @override
  String exploreTitleLanguageChip(String language) {
    return 'Nosaukumi: $language';
  }

  @override
  String get exploreClear => 'Notīrīt';

  @override
  String get exploreDone => 'Gatavs';

  @override
  String get exploreRemoveFilter => 'Noņemt filtru';

  @override
  String get exploreTitleRomaji => 'Romadži';

  @override
  String get exploreTitleNative => 'Oriģinālraksts';

  @override
  String get exploreTrendingTvShows => 'Šobrīd aktuāli seriāli';

  @override
  String get exploreAiringToday => 'Šodien ēterā';

  @override
  String get exploreAnimeTrending => 'Šobrīd aktuāli';

  @override
  String get exploreAnimeAiredRecently => 'Nesen sākušies';

  @override
  String get exploreAnimeTopSeason => 'Sezonas labākie';

  @override
  String get exploreAnimeBestLastSeason => 'Iepriekšējās sezonas labākie';

  @override
  String get exploreNeedsTmdbKey =>
      'Sadaļai “Izpētīt” nepieciešama TMDB atslēga';

  @override
  String get exploreNeedsTmdbKeyHint =>
      'Filmas un seriāli ir no TMDB. Anime un Stremio atslēgu nevajag.';

  @override
  String get exploreRowFailed => 'Neizdevās ielādēt šo sadaļu';

  @override
  String get exploreLoadFailed => 'Neizdevās ielādēt sadaļu “Izpētīt”';

  @override
  String exploreRated(String score) {
    return '★ $score';
  }

  @override
  String get titleTmdbUnreachable => 'TMDB neatbild, tāpēc avotus nevar atrast';

  @override
  String get sourcesCached => 'Kešatmiņā';

  @override
  String get sourcesOpensApp => 'Cita lietotne';

  @override
  String get libraryHistory => 'Vēsture';

  @override
  String get libraryNoDownloadsHint =>
      'Lejupielādētās filmas un sērijas varēsiet skatīties šeit, arī bezsaistē.';

  @override
  String get libraryNoBookmarks => 'Vēl nav grāmatzīmju';

  @override
  String get libraryNoBookmarksHint =>
      'Pievienojiet nosaukumu grāmatzīmēm tā informācijas lapā, un tas parādīsies šeit.';

  @override
  String get libraryNoHistory => 'Šeit vēl nekā nav';

  @override
  String get libraryNoHistoryHint => 'Šeit parādīsies viss, ko skatāties.';

  @override
  String get libraryDownloadsFailed => 'Neizdevās ielādēt lejupielādes';

  @override
  String get libraryBookmarksFailed => 'Neizdevās ielādēt grāmatzīmes';

  @override
  String get libraryHistoryFailed => 'Neizdevās ielādēt vēsturi';

  @override
  String get bookmark => 'Grāmatzīme';

  @override
  String get settingsFullScreenLine =>
      'Lietotne aizpilda ekrānu, un atskaņotājs izmanto TV izkārtojumu; paredzēts televizoram pievienotam datoram.';

  @override
  String get settingsGeneralLine => 'Valoda, sākuma cilne, skatīšanās vēsture';

  @override
  String get settingsSystemDefault => 'Sistēmas noklusējums';

  @override
  String get settingsWatchHistoryOn => 'Nodrošina sadaļu “Turpināt skatīties”';

  @override
  String get searchChipSiteCheck => 'verifikācija';

  @override
  String searchChipLabelSiteCheck(String provider) {
    return '$provider, tiek gaidīta verifikācija vietnē';
  }

  @override
  String get searchCheckStateChecking => 'Notiek automātiska verifikācija…';

  @override
  String get searchCheckStateOpening => 'Tiek atvērta verifikācija…';

  @override
  String get sourcesOpen => 'Atvērt';

  @override
  String get sourcesPeerToPeer => 'P2P';

  @override
  String extensionFailedBlocked(String host) {
    return '$host bloķēja šo savienojumu; mēģiniet bez VPN';
  }

  @override
  String extensionFailedHttp(String host, String status) {
    return '$host atbildēja ar kļūdu $status';
  }

  @override
  String get extensionNotHandled => 'Šāda veida saturs netiek atbalstīts';

  @override
  String sourcesOfSystem(String system) {
    return '$system avoti';
  }

  @override
  String get sourcesAsking => 'Notiek meklēšana papildinājumos…';

  @override
  String get sourcesSearchingLinks => 'Notiek avotu meklēšana…';

  @override
  String sourcesFromAddons(int links, int addons) {
    String _temp0 = intl.Intl.pluralLogic(
      links,
      locale: localeName,
      other: '$links avoti',
      one: '$links avots',
      zero: '$links avotu',
    );
    String _temp1 = intl.Intl.pluralLogic(
      addons,
      locale: localeName,
      other: '$addons papildinājumiem',
      one: '$addons papildinājuma',
      zero: '$addons papildinājumiem',
    );
    return '$_temp0 no $_temp1';
  }

  @override
  String sourcesFound(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Atrasti $count avoti',
      one: 'Atrasts $count avots',
      zero: 'Atrasti $count avoti',
    );
    return '$_temp0';
  }

  @override
  String sourcesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count avoti',
      one: '$count avots',
      zero: '$count avotu',
    );
    return '$_temp0';
  }

  @override
  String sourcesCountUnavailable(int count, int unavailable) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count avoti',
      one: '$count avots',
      zero: '$count avotu',
    );
    return '$_temp0, nav pieejami: $unavailable';
  }

  @override
  String sourcesWorking(int count) {
    return 'Darbojas: $count';
  }

  @override
  String sourcesWorkingUnavailable(int working, int unavailable) {
    return 'Darbojas: $working, nav pieejami: $unavailable';
  }

  @override
  String sourcesUnavailable(int count) {
    return 'Nav pieejami: $count';
  }

  @override
  String get sourcesTopPick => 'Labākā izvēle';

  @override
  String sourcesReady(int count) {
    return 'Gatavi atskaņošanai ($count)';
  }

  @override
  String get sourcesTested => 'Pārbaudīti';

  @override
  String get sourcesDirect => 'Tieša saite';

  @override
  String get sourcesNoneForTitle => 'Šim nosaukumam avotu nav';

  @override
  String get sourcesWaiting => 'Tiek gaidīts…';

  @override
  String sourcesBlocked(int status) {
    return 'Bloķēts ($status)';
  }

  @override
  String sourcesNotFound(int status) {
    return 'Nav atrasts ($status)';
  }

  @override
  String get sourcesUnreachable => 'Nav sasniedzams';

  @override
  String get sourcesTimedOut => 'Noildze';

  @override
  String get sourcesClearFilters => 'Notīrīt filtrus';

  @override
  String get sourcesEmptyNoneOn =>
      'Nav ieslēgts neviens papildinājums vai skrāperis, kas atrod avotus. Pievienojiet kādu sadaļā “Paplašinājumi”.';

  @override
  String get sourcesEmptyNoId =>
      'Šim nosaukumam nav TMDB vai IMDb ID, tāpēc avotus nevar atrast';

  @override
  String get sourcesEmptyNotHandledAddons =>
      'Nevienam no jūsu papildinājumiem nav avotu šāda veida saturam.';

  @override
  String get sourcesEmptyNotHandledScrapers =>
      'Nevienam no jūsu skrāperiem nav avotu šāda veida saturam.';

  @override
  String get sourcesEmptyNotHandledBoth =>
      'Nevienam no jūsu papildinājumiem vai skrāperiem nav avotu šāda veida saturam.';

  @override
  String get sourcesEmptyNothingFoundAddons =>
      'Neviens papildinājums neatrada avotus šim nosaukumam.';

  @override
  String get sourcesEmptyNothingFoundBoth =>
      'Neviens papildinājums vai skrāperis neatrada avotus šim nosaukumam.';

  @override
  String get sourcesEmptyAllFailedAddons =>
      'Neviens papildinājums neatbildēja. Pārbaudiet savienojumu vai atjauniniet papildinājumus.';

  @override
  String get sourcesEmptyAllFailedBoth =>
      'Neviens papildinājums un skrāperis neatbildēja. Pārbaudiet savienojumu vai atjauniniet paplašinājumus.';

  @override
  String sourcesEmptySomeFailedAddons(int failed, int total) {
    return 'Avoti nav atrasti. Papildinājumi ar kļūdu: $failed no $total.';
  }

  @override
  String sourcesEmptySomeFailedBoth(int failed, int total) {
    return 'Avoti nav atrasti. Papildinājumi un skrāperi ar kļūdu: $failed no $total.';
  }

  @override
  String get bookmarkRemoved => 'Noņemts no grāmatzīmēm';

  @override
  String get libraryUndo => 'Atsaukt';

  @override
  String get libraryCantOpen => 'Šo nosaukumu no šejienes nevar atvērt.';

  @override
  String get libraryRemoveFailed => 'Neizdevās noņemt. Mēģiniet vēlreiz.';

  @override
  String get libraryStillLoading =>
      'Paplašinājumi vēl tiek ielādēti. Pēc brīža mēģiniet vēlreiz.';

  @override
  String get historyTitle => 'Skatīšanās vēsture';

  @override
  String get historyOff =>
      'Skatīšanās vēsture ir izslēgta, tāpēc nekas jauns netiek pievienots.';

  @override
  String get libraryDownloadQueue => 'Lejupielāžu rinda';

  @override
  String get libraryInProgress => 'Procesā';

  @override
  String libraryCountDownloading(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'aktīvas: $countString';
  }

  @override
  String libraryCountQueued(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'rindā: $countString';
  }

  @override
  String libraryCountWaiting(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'gaida: $countString';
  }

  @override
  String libraryCountPaused(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'pauzētas: $countString';
  }

  @override
  String libraryCountFailed(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'neizdevās: $countString';
  }

  @override
  String libraryCountDone(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'pabeigtas: $countString';
  }

  @override
  String get libraryStatusQueued => 'Rindā';

  @override
  String get libraryStatusStarting => 'Tiek sākta';

  @override
  String get libraryStatusWaiting => 'Gaida';

  @override
  String get libraryReasonNoSpace => 'Nepietiek vietas';

  @override
  String get libraryReasonConnection => 'Pārtrūka savienojums';

  @override
  String get libraryReasonNoAccess => 'Nav piekļuves mapei';

  @override
  String get libraryReasonLink => 'Saite vairs nedarbojas';

  @override
  String get libraryReasonNoLink => 'Avots nav atrasts';

  @override
  String get libraryFindsLink => 'Tiek meklēta jauna saite';

  @override
  String get libraryReasonUnsupported => 'Šo veidu nevar saglabāt';

  @override
  String get libraryFileGone =>
      'Fails nav atrasts. Tas ir pārvietots vai dzēsts.';

  @override
  String get libraryFileOutOfReach =>
      'Mape nav sasniedzama. Vai karte vai disks ir pievienots?';

  @override
  String libraryEpisodeNamed(String number, String name) {
    return '$number: $name';
  }

  @override
  String get libraryShowEpisodes => 'Rādīt sērijas';

  @override
  String get libraryHideEpisodes => 'Paslēpt sērijas';

  @override
  String libraryArrived(String received, String total) {
    return '$received / $total';
  }

  @override
  String libraryArrivedAbout(String received, String total) {
    return '$received / ap $total';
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
    return 'Aptuveni $size';
  }

  @override
  String get settingsGroupPreferences => 'Preferences';

  @override
  String get settingsGroupApp => 'Lietotne';

  @override
  String get settingsSkystreamLine => 'Repozitoriji un to paplašinājumi';

  @override
  String get settingsNuvioLine => 'Skrāperi, kas atrod avotus';

  @override
  String get settingsStremioLine => 'Katalogi, avoti un subtitri';

  @override
  String get settingsAppLine => 'Izstrādātāja opcijas';

  @override
  String get settingsAboutLine => 'Izstrādātājs, kopiena, versija';

  @override
  String get settingsNotSaved =>
      'Neizdevās to saglabāt. Izmaiņas darbosies, līdz aizvērsiet lietotni.';

  @override
  String get settingsSkystream => 'SkyStream pakalpojumu sniedzēji';

  @override
  String get settingsApp => 'Dati un izstrādātājs';

  @override
  String sourceNumber(int number) {
    return '$number. avots';
  }

  @override
  String get librarySelect => 'Atlasīt';

  @override
  String librarySelectedCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Atlasīts: $countString';
  }

  @override
  String librarySelectedOf(int selected, int count) {
    final intl.NumberFormat selectedNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String selectedString = selectedNumberFormat.format(selected);
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Atlasīts: $selectedString no $countString';
  }

  @override
  String get librarySelectAll => 'Atlasīt visu';

  @override
  String get libraryDeselectAll => 'Noņemt visu atlasi';

  @override
  String get libraryCancelSelection => 'Atcelt atlasi';

  @override
  String get librarySelectDone => 'Gatavs';

  @override
  String get libraryDeleteSelected => 'Dzēst atlasīto';

  @override
  String libraryDeleteCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Dzēst ($countString)';
  }

  @override
  String get libraryDeleteOne => 'Vai dzēst šo lejupielādi?';

  @override
  String libraryDeleteEpisodes(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Vai dzēst $countString sērijas?',
      one: 'Vai dzēst $countString sēriju?',
      zero: 'Vai dzēst $countString sērijas?',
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
      other: 'Vai dzēst $countString lejupielādes?',
      one: 'Vai dzēst $countString lejupielādi?',
      zero: 'Vai dzēst $countString lejupielādes?',
    );
    return '$_temp0';
  }

  @override
  String libraryDeleteOneBody(String name) {
    return 'No šīs ierīces tiks dzēsts: $name.';
  }

  @override
  String libraryDeleteManyBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count lejupielādes tiks dzēstas no šīs ierīces.',
      one: '$count lejupielāde tiks dzēsta no šīs ierīces.',
      zero: '$count lejupielādes tiks dzēstas no šīs ierīces.',
    );
    return '$_temp0';
  }

  @override
  String libraryDeleteFrees(String size) {
    return 'Tas atbrīvos $size.';
  }

  @override
  String libraryDeletePartBody(String name) {
    return 'Tiks dzēsta jau lejupielādētā daļa: $name.';
  }

  @override
  String libraryDeletePartsBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Tiks dzēsta jau lejupielādētā daļa.',
      one: 'Tiks dzēsta jau lejupielādētā daļa.',
      zero: 'Tiks dzēsta jau lejupielādētā daļa.',
    );
    return '$_temp0';
  }

  @override
  String get libraryRemoveQuestion => 'Vai noņemt no saraksta?';

  @override
  String libraryRemoveGone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Lejupielādētais vairs nav atrodams.',
      one: 'Lejupielādētais vairs nav atrodams.',
      zero: 'Lejupielādētais vairs nav atrodams.',
    );
    return '$_temp0';
  }

  @override
  String libraryRemoveOutOfReach(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Lejupielādētais tagad nav sasniedzams, tāpēc paliks savā vietā.',
      one: 'Lejupielādētais tagad nav sasniedzams, tāpēc paliks savā vietā.',
      zero: 'Lejupielādētais tagad nav sasniedzams, tāpēc paliks savā vietā.',
    );
    return '$_temp0';
  }

  @override
  String libraryRefusedOne(String name) {
    return 'Neizdevās dzēst: $name';
  }

  @override
  String libraryRefusedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Neizdevās dzēst $count lejupielādes',
      one: 'Neizdevās dzēst $count lejupielādi',
      zero: 'Neizdevās dzēst $count lejupielādes',
    );
    return '$_temp0';
  }

  @override
  String libraryRefusedBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Lejupielādētais paliks savā vietā. Vai noņemt tikai no saraksta?',
      one: 'Lejupielādētais paliks savā vietā. Vai noņemt tikai no saraksta?',
      zero: 'Lejupielādētais paliks savā vietā. Vai noņemt tikai no saraksta?',
    );
    return '$_temp0';
  }

  @override
  String get libraryKeep => 'Paturēt';

  @override
  String libraryStayOutOfReach(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count lejupielādes paliek sarakstā. To mapes tagad nav sasniedzamas.',
      one:
          '$count lejupielāde paliek sarakstā. Tās mape tagad nav sasniedzama.',
      zero:
          '$count lejupielādes paliek sarakstā. To mapes tagad nav sasniedzamas.',
    );
    return '$_temp0';
  }

  @override
  String libraryStayRefused(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count lejupielādes neizdevās dzēst, un tās paliek sarakstā.',
      one: '$count lejupielādi neizdevās dzēst, un tā paliek sarakstā.',
      zero: '$count lejupielādes neizdevās dzēst, un tās paliek sarakstā.',
    );
    return '$_temp0';
  }

  @override
  String get libraryRemoveLater =>
      'To vēl nevar noņemt. Pēc brīža mēģiniet vēlreiz.';

  @override
  String get libraryDeleted => 'Dzēsts';

  @override
  String get libraryCancelDownload => 'Atcelt lejupielādi';

  @override
  String get libraryCancelQuestion => 'Vai atcelt šo lejupielādi?';

  @override
  String libraryCancelBody(String size) {
    return 'Tiks dzēsta jau lejupielādētā daļa: $size.';
  }

  @override
  String get libraryDownloadFailed => 'Lejupielāde neizdevās';

  @override
  String libraryStartFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Neizdevās sākt $count lejupielādes. Mēģiniet vēlreiz.',
      one: 'Neizdevās sākt $count lejupielādi. Mēģiniet vēlreiz.',
      zero: 'Neizdevās sākt $count lejupielādes. Mēģiniet vēlreiz.',
    );
    return '$_temp0';
  }

  @override
  String get libraryQueuedHint => 'Sāksies, kad būs pabeigta cita lejupielāde.';

  @override
  String get libraryWaits => 'Turpināsies automātiski.';

  @override
  String get libraryWaitsNetwork => 'Nav savienojuma. Turpināsies automātiski.';

  @override
  String get libraryWaitsBusy => 'Vietne ir aizņemta. Turpināsies automātiski.';

  @override
  String get libraryOnlyWhileOpen =>
      'Lejupielāde notiek tikai tad, kad lietotne SkyStream ir atvērta.';

  @override
  String get libraryReasonTooLarge =>
      'Šajā diskā nevar glabāt failus, kas lielāki par 4 GB';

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
  String get libraryTimeSoon => 'mazāk par minūti';

  @override
  String get libraryPauseAll => 'Pauzēt visu';

  @override
  String get libraryResumeAll => 'Atsākt visu';

  @override
  String get libraryDownloadAgain => 'Lejupielādēt vēlreiz';

  @override
  String get libraryWaitingNetwork => 'Nav savienojuma';

  @override
  String get libraryWaitingBusy => 'Vietne ir aizņemta';

  @override
  String libraryTimeLeft(String time) {
    return 'atlicis: $time';
  }

  @override
  String get playerReasonUnsupported =>
      'šāda veida avots šajā ierīcē nav atskaņojams';

  @override
  String get homePreviousSlide => 'Iepriekšējais slaids';

  @override
  String get homeNextSlide => 'Nākamais slaids';

  @override
  String get bookmarkAdded => 'Pievienots grāmatzīmēm';

  @override
  String syncedRemoved(String title) {
    return 'Noņemts no Trakt: $title';
  }

  @override
  String get exploreSource => 'Satura avots';

  @override
  String get exploreSourceMovies => 'Filmas un seriāli';

  @override
  String get exploreSourceMoviesFrom => 'Filmas un seriāli no TMDB';

  @override
  String get exploreSourceAnimeFrom => 'Anime no AniList';

  @override
  String exploreSourceNamed(String source) {
    return 'Satura avots: $source';
  }

  @override
  String get exploreFilterOn => 'filtrs ieslēgts';

  @override
  String get searchProvidersNone => 'Nav atrasts neviens sniedzējs';

  @override
  String get homeRefresh => 'Atsvaidzināt';

  @override
  String get exploreHeroFailed => 'Neizdevās ielādēt šo saturu';

  @override
  String get exploreNothingMatches => 'Šiem filtriem nekas neatbilst';

  @override
  String get exploreNothingHere => 'Pašlaik šeit nekā nav';

  @override
  String get settingsGroupAccounts => 'Konti un tīkls';

  @override
  String get settingsLinkElsewhere => 'Atveriet šo adresi tālrunī vai datorā';

  @override
  String get settingsLinkNotOpened => 'Neizdevās atvērt šo adresi';

  @override
  String libraryEpisodeVoice(String episode, String voice) {
    return '$episode ($voice)';
  }

  @override
  String titleEpisodeNumber(int number) {
    return '$number. sērija';
  }

  @override
  String get titleEpisodeNoName => 'Sērija';

  @override
  String titleEpisodesInRange(String range) {
    return 'Sērijas $range';
  }

  @override
  String titleSpokenRating(String score) {
    return 'Vērtējums: $score';
  }

  @override
  String titleSpokenMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count minūtes',
      one: '$count minūte',
      zero: '$count minūšu',
    );
    return '$_temp0';
  }

  @override
  String titleSpokenMinutesLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Atlikušas $count minūtes',
      one: 'Atlikusi $count minūte',
      zero: 'Atlikušas $count minūtes',
    );
    return '$_temp0';
  }

  @override
  String titlePlayerNotInstalled(String player) {
    return 'Atskaņotājs $player nav instalēts, tāpēc tika izmantots iebūvētais atskaņotājs.';
  }

  @override
  String titlePlayerFailed(String player) {
    return 'Atskaņotājs $player nevarēja to atvērt, tāpēc tika izmantots iebūvētais atskaņotājs.';
  }

  @override
  String titlePlayerMayFail(String player) {
    return 'Atskaņotājs $player, iespējams, to neatskaņos.';
  }

  @override
  String get sourcesRefresh => 'Atsvaidzināt';

  @override
  String get sourcesDetails => 'Informācija';

  @override
  String get sourcesDetailsHide => 'Paslēpt';

  @override
  String sourcesStatusAddons(int count) {
    return 'Papildinājumu statuss · $count';
  }

  @override
  String sourcesStatusScrapers(int count) {
    return 'Nuvio skrāperi · $count';
  }

  @override
  String sourcesStatusBoth(int count) {
    return 'Papildinājumi un skrāperi · $count';
  }

  @override
  String sourcesTriedIds(String ids) {
    return 'Izmēģinātie ID: $ids';
  }

  @override
  String get sourcesCopy => 'Kopēt';

  @override
  String get sourcesCopied => 'Diagnostika nokopēta';

  @override
  String get sourcesWhy => 'Kāpēc?';

  @override
  String get sourcesNoLink => 'Šim avotam nav izmantojamas saites.';

  @override
  String sourcesOpenFailed(String name) {
    return 'Neizdevās atvērt: $name.';
  }

  @override
  String get seasonSpecials => 'Īpašās sērijas';

  @override
  String get libraryNoticeRunning => 'Notiek lejupielāde';

  @override
  String get libraryNoticeFinished => 'Lejupielādēts';

  @override
  String get libraryNoticeStopped =>
      'Lejupielāde apstājās. Atveriet SkyStream, lai turpinātu.';

  @override
  String playerNameAndState(String name, String state) {
    return '$name: $state';
  }

  @override
  String get watchParty => 'Kopīgs seanss';

  @override
  String get partyStart => 'Sākt kopīgu seansu';

  @override
  String get partyAbout =>
      'Katrs atskaņo filmu no saviem paplašinājumiem. Kopīgas ir vieta filmā, pauze un tērzēšana.';

  @override
  String get partyCode => 'Pievienošanās kods';

  @override
  String get partyShare => 'Kopīgot';

  @override
  String partyInvitation(String title, String code) {
    return 'Skaties kopā ar mani “$title” lietotnē SkyStream. Atver sadaļu “Iestatījumi”, izvēlies “Pievienoties ar kodu” un ievadi $code.';
  }

  @override
  String get partyHere => 'Šobrīd seansā';

  @override
  String get partyInvite => 'Uzaicināt';

  @override
  String get partyChat => 'Tērzēšana';

  @override
  String partyYou(String name) {
    return '$name (jūs)';
  }

  @override
  String get partyGuest => 'Viesis';

  @override
  String get partyHost => 'Rīkotājs';

  @override
  String get partyReady => 'Viss gatavs';

  @override
  String get partyLooking => 'Tiek meklēts avots';

  @override
  String get partyNoSource => 'Avots nav atrasts';

  @override
  String get partyAway => 'Uz brīdi prom';

  @override
  String get partyTogether => 'Sākt kopā';

  @override
  String get partyHostStarts => 'Filmu sāk rīkotājs.';

  @override
  String get partyComeBack => 'Atpakaļ pie filmas';

  @override
  String get partyMissing =>
      'Nevienā no jūsu paplašinājumiem tās nav. Izvēlieties avotu manuāli, un filma tiks rādīta no tās pašas vietas kā pārējiem.';

  @override
  String get partyByHand =>
      'Izvēlieties avotu, un filma tiks rādīta no tās pašas vietas kā pārējiem.';

  @override
  String get partyEveryone => 'Ikviens var pauzēt';

  @override
  String get partyLeave => 'Pamest seansu';

  @override
  String get partyName => 'Jūsu vārds';

  @override
  String get partyJoin => 'Pievienoties ar kodu';

  @override
  String get partyJoinLine => 'Skatieties kopā ar kādu, kas rīko kopīgu seansu';

  @override
  String get partyJoinNow => 'Pievienoties';

  @override
  String get partyCodeWrong => 'Kodā ir astoņas rakstzīmes: burti un cipari.';

  @override
  String get partyConnecting => 'Notiek savienošana…';

  @override
  String get partyAgain => 'Tiek atjaunots savienojums…';

  @override
  String get partyNotThere =>
      'Seansa ar šādu kodu nav. Iespējams, tas jau ir beidzies.';

  @override
  String get partyFull => 'Šajā seansā vairs nav vietu.';

  @override
  String get partyTooMany =>
      'Pārāk daudz mēģinājumu. Mēģiniet vēlreiz pēc stundas.';

  @override
  String get partyClosed =>
      'Kopīgi seansi pašlaik nav pieejami. Vēlāk mēģiniet vēlreiz.';

  @override
  String get partyOffline =>
      'Ar seansu nevar savienoties. Pārbaudiet savienojumu.';

  @override
  String get partyOver => 'Seanss ir beidzies.';

  @override
  String get partyMessage => 'Ziņa';

  @override
  String get partySend => 'Sūtīt';

  @override
  String get partyNoMessages => 'Ziņu vēl nav';

  @override
  String partyPaused(String name) {
    return 'Pauzēts visiem: $name';
  }

  @override
  String get partyYouPaused => 'Pauzēts visiem: jūs';

  @override
  String partyWaitingFor(String name) {
    return 'Gaidām: $name';
  }

  @override
  String partyWaitingForMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Gaidām $count cilvēkus',
      one: 'Gaidām $count cilvēku',
      zero: 'Gaidām $count cilvēkus',
    );
    return '$_temp0';
  }

  @override
  String partyPeople(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Šeit ir $count cilvēki',
      one: 'Šeit ir $count cilvēks',
      zero: 'Šeit ir $count cilvēki',
    );
    return '$_temp0';
  }

  @override
  String get partyOnlyHostPauses => 'Pauzēt var tikai rīkotājs';

  @override
  String get partyOnlyHostJumps => 'Pārtīt var tikai rīkotājs';

  @override
  String get partyOnlyHostPicks =>
      'Izvēlēties, ko skatīties, var tikai rīkotājs';

  @override
  String get partyGoesOn => 'Jūs joprojām piedalāties kopīgajā seansā.';

  @override
  String partySwitch(String title) {
    return 'Pārslēgt uz “$title”';
  }

  @override
  String get partyNoSwitch => 'Pašlaik nevar izvēlēties citu filmu.';

  @override
  String playerOptionsSubtitles(String track) {
    return 'Opcijas, subtitri: $track';
  }

  @override
  String get playerSeekBar => 'Norises josla';

  @override
  String playerSpokenHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count stundas',
      one: '$count stunda',
      zero: '$count stundu',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count minūtes',
      one: '$count minūte',
      zero: '$count minūšu',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sekundes',
      one: '$count sekunde',
      zero: '$count sekunžu',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenPlace(String time, String length) {
    return '$time, kopā: $length';
  }

  @override
  String get playerShowControls => 'Rādīt vadīklas';

  @override
  String get playerNextEpisode => 'Nākamā sērija';

  @override
  String playerNextEpisodeIn(int count) {
    return 'Nākamā sērija pēc $count s';
  }

  @override
  String playerNextStartsAfter(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Automātiski sāksies pēc $count sekundēm',
      one: 'Automātiski sāksies pēc $count sekundes',
      zero: 'Automātiski sāksies pēc $count sekundēm',
    );
    return '$_temp0';
  }

  @override
  String playerNextSkips(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Izlaiž $count fillera sērijas',
      one: 'Izlaiž $count fillera sēriju',
      zero: 'Izlaiž $count fillera sērijas',
    );
    return '$_temp0';
  }

  @override
  String get settingsNotSavedUndone => 'Neizdevās to saglabāt.';

  @override
  String get settingsPlayerLine => 'Žesti, atskaņošana, kvalitāte, pogas';

  @override
  String get settingsPlayerGestures => 'Skārienžesti';

  @override
  String get settingsPlayerPlayback => 'Atskaņošana';

  @override
  String get settingsPlayerControls => 'Vadīklas';

  @override
  String get settingsMaximumVolume => 'Maksimālais skaļums';

  @override
  String settingsVolumeLouder(int percent) {
    return '$percent% · skaļāk par oriģinālu';
  }

  @override
  String settingsVolumeNoBoost(int percent) {
    return '$percent% · bez pastiprinājuma';
  }

  @override
  String get settingsMaximumVolumeHelp =>
      'Virs 100% atskaņotājs padara skaņu skaļāku, nekā tā ierakstīta. Klusas filmas kļūst skaļākas, bet skaļas var skanēt kropļoti.';

  @override
  String get settingsQualityFilter => 'Kvalitātes filtra režīms';

  @override
  String get settingsQualityFilterAll => 'Rādīt visus (tikai kārtot)';

  @override
  String get settingsQualityFilterAllLine =>
      'Avoti tiek kārtoti pēc jūsu kvalitātes preferences, bet neviens netiek paslēpts.';

  @override
  String get settingsQualityFilterHideBelow => 'Paslēpt avotus zem preferences';

  @override
  String get settingsQualityFilterHideBelowLine =>
      'Tiek rādīti tikai avoti jūsu vēlamajā vai augstākā kvalitātē. Ja neviens neatbilst, tiek rādīti visi avoti.';

  @override
  String get settingsQualityFilterHideAbove =>
      'Paslēpt avotus virs preferences';

  @override
  String get settingsQualityFilterHideAboveLine =>
      'Tiek rādīti tikai avoti jūsu vēlamajā vai zemākā kvalitātē (datu taupīšanas režīms). Ja neviens neatbilst, tiek rādīti visi avoti.';

  @override
  String get settingsQualityFilterNote =>
      'Kvalitātes preference (Wi-Fi / mobilie dati) nosaka, kurš līmenis ir šī filtra slieksnis.';

  @override
  String get settingsSubtitlesLine => 'Noklusējums, izmērs, krāsa, novietojums';

  @override
  String get settingsSubtitlesAppearance => 'Izskats';

  @override
  String get settingsSubtitlesPreview => 'Subtitru priekšskatījums';

  @override
  String get settingsNetworkLine => 'DNS caur HTTPS, GitHub starpniekserveris';

  @override
  String get settingsDnsLine =>
      'Vietņu adreses visā lietotnē un tās paplašinājumos tiek meklētas, izmantojot šifrētu savienojumu.';

  @override
  String settingsDnsSilent(String service) {
    return '$service · neatbild, tāpēc tiek izmantots ierīces DNS';
  }

  @override
  String get settingsDnsAddressNeeded =>
      'Ievadiet adresi, kas sākas ar https://';

  @override
  String settingsDnsNoAnswer(String host) {
    return '$host neatbild.';
  }

  @override
  String settingsDnsNotDns(String host) {
    return '$host atbild, bet ne kā DNS caur HTTPS serveris.';
  }

  @override
  String settingsDnsRefused(String host) {
    return '$host atsakās atbildēt šai lietotnei.';
  }

  @override
  String settingsDnsBlocksAds(String host) {
    return '$host · reklāmu bloķēšana';
  }

  @override
  String get settingsSaveAnyway => 'Tik un tā saglabāt';

  @override
  String get libraryFolder => 'Lejupielāžu atrašanās vieta';

  @override
  String get libraryFolderUsual => 'Šīs ierīces lejupielāžu mape';

  @override
  String get libraryFolderOther => 'Cita mape';

  @override
  String get libraryFolderOtherHint => 'Kartē, diskā vai citur';

  @override
  String get libraryFolderNote =>
      'Video tur tiks saglabāti mapē Skystream. Jau lejupielādētais paliks savā vietā.';

  @override
  String get libraryFolderTrying =>
      'Tiek pārbaudīts, vai lietotne var tur saglabāt…';

  @override
  String get libraryFolderFull => 'Šajā mapē vairs nav vietas.';

  @override
  String get libraryFolderNotAllowed =>
      'Lietotnei nav atļauts tur saglabāt. To var mainīt ierīces iestatījumos.';

  @override
  String get libraryFolderUnwritable =>
      'Lietotne nevar saglabāt šajā mapē. Izvēlieties citu.';

  @override
  String get libraryFolderGone =>
      'Šī mape nav sasniedzama. Vai disks vai karte joprojām ir pievienota?';

  @override
  String get libraryFolderNoWindow => 'Šajā ierīcē nevar izvēlēties mapi.';

  @override
  String get libraryParallel => 'Paralēlās lejupielādes';

  @override
  String libraryParallelCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count vienlaikus',
      one: '$count vienlaikus',
      zero: '$count vienlaikus',
    );
    return '$_temp0';
  }

  @override
  String get libraryConnections => 'Savienojumi vienai lejupielādei';

  @override
  String libraryConnectionsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count savienojumi',
      one: '$count savienojums',
      zero: '$count savienojumu',
    );
    return '$_temp0';
  }

  @override
  String get libraryConnectionsNote =>
      'Ar vairākiem savienojumiem var būt ātrāk. Dažas vietnes atļauj tikai vienu.';

  @override
  String get searchMoviesAndShows => 'Filmas un seriāli';

  @override
  String searchIn(String what) {
    return 'Meklēšana: $what';
  }

  @override
  String searchStatusProviders(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sniedzēji',
      one: '$count sniedzējs',
      zero: '$count sniedzēju',
    );
    return '$_temp0';
  }

  @override
  String searchStatusAnswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'atbildēja: $count',
      one: 'atbildēja: $count',
      zero: 'atbildēja: $count',
    );
    return '$_temp0';
  }

  @override
  String searchStatusAllAnswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'meklēšana pabeigta',
      one: 'meklēšana pabeigta',
      zero: 'meklēšana pabeigta',
    );
    return '$_temp0';
  }

  @override
  String searchStatusFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'neizdevās: $count',
      one: 'neizdevās: $count',
      zero: 'neizdevās: $count',
    );
    return '$_temp0';
  }

  @override
  String searchStatusSiteChecks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'gaida verifikāciju: $count',
      one: 'gaida verifikāciju: $count',
      zero: 'gaida verifikāciju: $count',
    );
    return '$_temp0';
  }

  @override
  String get searchOneSearching => 'Notiek meklēšana…';

  @override
  String get searchOneSiteCheck => 'Tiek gaidīta verifikācija vietnē';

  @override
  String searchOneSoFar(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count rezultāti',
      one: '$count rezultāts',
      zero: '$count rezultātu',
    );
    return 'Pagaidām $_temp0';
  }

  @override
  String get gridAddonGone =>
      'Šis papildinājums ir izslēgts vai vairs nav instalēts';

  @override
  String get gridManageAddons => 'Uz papildinājumiem';

  @override
  String get exploreSourceStremioFrom => 'Katalogi no jūsu papildinājumiem';

  @override
  String get exploreStremio => 'Pārlūkot Stremio';

  @override
  String exploreAddonCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count papildinājumi',
      one: '$count papildinājums',
      zero: '$count papildinājumu',
    );
    return '$_temp0';
  }

  @override
  String exploreCatalogCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count katalogi',
      one: '$count katalogs',
      zero: '$count katalogu',
    );
    return '$_temp0';
  }

  @override
  String get exploreNoStreams =>
      'Nevienam no jūsu papildinājumiem vēl nav avotu. Lai kaut ko atskaņotu, instalējiet tādu, kuram tie ir.';

  @override
  String get exploreNoAddons => 'Vēl nav papildinājumu';

  @override
  String get exploreNoAddonsHint =>
      'Instalējiet Cinemeta, lai iegūtu katalogus, un pēc tam papildinājumu, kuram ir avoti.';

  @override
  String get exploreNoCatalogs => 'Nav katalogu, ko pārlūkot';

  @override
  String get exploreNoCatalogsHint =>
      'Nevienam no jūsu papildinājumiem to nav. Papildinājumam Cinemeta ir.';

  @override
  String get exploreCatalogsEmpty => 'Jūsu katalogi pašlaik ir tukši';

  @override
  String get exploreSearchNone => 'Nekas netika atrasts';

  @override
  String get exploreSearchNoneHint =>
      'Izmēģiniet citu nosaukumu vai pārbaudiet pareizrakstību.';

  @override
  String homeCheckRunning(String site) {
    return 'Automātiska verifikācija vietnē $site…';
  }

  @override
  String get playerPlaysFromStartOnly =>
      'Šajā avotā nevar pārtīt. To var atskaņot tikai no sākuma.';

  @override
  String get playerMinuteMissing =>
      'Šajā video trūkst aptuveni minūti gara fragmenta.';

  @override
  String get playerSubtitlesNotLoaded => 'Šos subtitrus neizdevās ielādēt.';

  @override
  String get playerAudioNotPlayable => 'Šo audio celiņu nevar atskaņot.';

  @override
  String get playerReasonUndecodable =>
      'šī ierīce nevar atskaņot šo video formātu';

  @override
  String get settingsDefaultPlayerNote =>
      'Citam atskaņotājam jābūt jau instalētam. Tajā skatītais netiek pievienots jūsu vēsturei.';

  @override
  String get settingsLinkQrCode => 'Šīs adreses QR kods';

  @override
  String get accountSubtitleServices => 'Subtitru pakalpojumi';

  @override
  String get accountBuiltIn => 'Iebūvēta piekļuve';

  @override
  String get accountOwnKey => 'Jūsu API atslēga';

  @override
  String get accountKeySaved => 'API atslēga saglabāta';

  @override
  String get accountNotSet => 'Nav iestatīts';

  @override
  String accountSignedInAs(String name) {
    return 'Konts: $name';
  }

  @override
  String accountSetUp(String service) {
    return 'Pakalpojums $service ir iestatīts.';
  }

  @override
  String get accountKeyOptional => 'API atslēga (neobligāti)';

  @override
  String get accountKeyNeeded => 'Ievadiet savu API atslēgu.';

  @override
  String get accountBothOrNeither =>
      'Aizpildiet gan vārdu, gan paroli vai atstājiet abus laukus tukšus.';

  @override
  String get accountShowPassword => 'Rādīt paroli';

  @override
  String get accountCreate => 'Izveidot kontu';

  @override
  String get accountGetKey => 'Iegūt atslēgu';

  @override
  String get accountSubDlFetch =>
      'Varat arī pierakstīties, lai atslēga tiktu iegūta automātiski. Parole netiek saglabāta.';

  @override
  String accountKeyUnknown(String service) {
    return '$service nepazīst šo atslēgu. Vēlreiz nokopējiet to no sava konta.';
  }

  @override
  String accountSignInRefused(String service) {
    return '$service nepieņem šo vārdu vai paroli.';
  }

  @override
  String accountWithoutKey(String service) {
    return 'Šim $service kontam vēl nav atslēgas. Izveidojiet to pakalpojuma vietnē.';
  }

  @override
  String accountNoAnswer(String service) {
    return '$service neatbild. Pārbaudiet savienojumu.';
  }

  @override
  String accountPause(String service) {
    return '$service lūdz pagaidīt. Vēlāk mēģiniet vēlreiz.';
  }

  @override
  String accountPauseMinutes(String service, int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: '$service lūdz pagaidīt. Mēģiniet vēlreiz pēc $minutes minūtēm.',
      one: '$service lūdz pagaidīt. Mēģiniet vēlreiz pēc $minutes minūtes.',
      zero: '$service lūdz pagaidīt. Mēģiniet vēlreiz pēc $minutes minūtēm.',
    );
    return '$_temp0';
  }

  @override
  String accountBlocked(String service) {
    return '$service datu vietā atsūtīja tīmekļa lapu. Iespējams, datus bloķē jūsu tīkls vai aizsardzība pret robotiem. Izmēģiniet citu tīklu.';
  }

  @override
  String accountBlockedTryDns(String service) {
    return '$service datu vietā atsūtīja tīmekļa lapu. Iespējams, datus bloķē jūsu tīkls vai aizsardzība pret robotiem. Izmēģiniet citu tīklu vai ieslēdziet DNS caur HTTPS: Iestatījumi › Tīkls.';
  }

  @override
  String accountUnreadable(String service) {
    return '$service sniedza atbildi, ko SkyStream nesaprot.';
  }

  @override
  String get accountUnprotected =>
      'Šī datora aizsargātā krātuve nepieņem SkyStream pierakstīšanās datus. Tie tiek glabāti lietotnes iestatījumu failā, kur tos var nolasīt citas programmas.';

  @override
  String get settingsIntegrations => 'Integrācijas un metadati';

  @override
  String get settingsIntegrationsLine => 'TMDB atslēga, izlaišanas pogas';

  @override
  String get settingsMetadata => 'Metadati';

  @override
  String get settingsSkipping => 'Izlaišanas pogas';

  @override
  String get settingsAnimeSkip => 'AnimeSkip';

  @override
  String get settingsAnimeSkipLine => 'Atrod anime ievadu un noslēgumu · Beta';

  @override
  String get settingsIntroDb => 'IntroDB';

  @override
  String get settingsIntroDbLine => 'Atrod seriālu ievadu · Beta';

  @override
  String get accountTmdbKey => 'TMDB API atslēga';

  @override
  String get accountTmdbNuvio => 'Tiek izmantota Nuvio atslēga';

  @override
  String get accountTmdbMissing =>
      'Nav iestatīta. Tā vajadzīga sadaļai “Izpētīt” un plakātiem.';

  @override
  String get accountTmdbHelp =>
      'Filmas un seriāli sadaļā “Izpētīt”, plakāti un apraksti ir no TMDB. Sava atslēga ir bez maksas.';

  @override
  String get accountTmdbLongToken =>
      'Šis ir garais TMDB piekļuves marķieris. Tā vietā nokopējiet īsāko API atslēgu.';

  @override
  String get accountTmdbEnter => 'Ievadīt TMDB atslēgu';

  @override
  String get accountNuvioTmdbKey => 'Noņemt Nuvio TMDB atslēgu';

  @override
  String get accountNuvioTmdbKeyLine => 'Iepriekš saglabāta Nuvio spraudņiem';

  @override
  String get accountNuvioTmdbRemove => 'Vai noņemt Nuvio TMDB atslēgu?';

  @override
  String get accountNuvioTmdbRemoveBody =>
      'Nuvio spraudņi turpmāk izmantos to pašu atslēgu, ko pārējā lietotne.';

  @override
  String accountSignInEnded(String service) {
    return '$service: pierakstīšanās sesija ir beigusies.';
  }

  @override
  String get accountSignInAgain =>
      'Pierakstieties vēlreiz: Iestatījumi › Konti.';

  @override
  String get accountTrakt => 'Trakt';

  @override
  String get accountSimkl => 'Simkl';

  @override
  String get accountMyAnimeList => 'MyAnimeList';

  @override
  String get accountAniList => 'AniList';

  @override
  String get accountTracking => 'Skatīšanās uzskaite';

  @override
  String get accountSectionLine =>
      'Subtitri, skatīšanās uzskaite, Debrid un citi';

  @override
  String get accountConnected => 'Konts saistīts';

  @override
  String get accountNotConnected => 'Konts nav saistīts';

  @override
  String get accountEnded =>
      'Pierakstīšanās sesija ir beigusies. Pierakstieties vēlreiz.';

  @override
  String get accountStuck =>
      'SkyStream nevar nolasīt šos pierakstīšanās datus. Mēģiniet vēlreiz vai pierakstieties no jauna.';

  @override
  String get accountStuckKeyring =>
      'SkyStream nevar nolasīt šos pierakstīšanās datus. Atbloķējiet atslēgu saišķi vai pierakstieties no jauna.';

  @override
  String accountConnect(String service) {
    return 'Saistīt $service kontu';
  }

  @override
  String accountCodeHelpOpen(String service) {
    return 'Atveriet $service lapu un atļaujiet tur SkyStream piekļuvi. Kods jau būs ievadīts.';
  }

  @override
  String get accountCodeHelpScan => 'Varat arī noskenēt QR kodu ar tālruni.';

  @override
  String get accountCodeHelpTv =>
      'Noskenējiet QR kodu ar tālruni vai atveriet adresi jebkurā ierīcē un ievadiet kodu. Pēc tam atļaujiet tur SkyStream piekļuvi.';

  @override
  String accountCodeOpen(String site) {
    return 'Atvērt $site';
  }

  @override
  String get accountCodeCopy => 'Kopēt kodu';

  @override
  String get accountCodeAsking => 'Tiek iegūts kods…';

  @override
  String accountCodeWaiting(String service) {
    return 'Tiek gaidīta atbilde no $service…';
  }

  @override
  String accountCodeTrying(String service) {
    return '$service neatbild. Notiek atkārtots mēģinājums…';
  }

  @override
  String accountCodeNoBrowser(String address) {
    return 'Pārlūks netika atvērts. Jebkurā ierīcē atveriet $address un ievadiet kodu.';
  }

  @override
  String get accountCodeExpired => 'Koda derīgums ir beidzies.';

  @override
  String get accountCodeNew => 'Iegūt jaunu kodu';

  @override
  String accountDeclined(String service) {
    return 'Jūs noraidījāt pieprasījumu pakalpojumā $service.';
  }

  @override
  String accountReadOnly(String service) {
    return '$service piešķīra tikai lasīšanas tiesības, tāpēc neko nevarēja nosūtīt. Atļaujiet SkyStream arī rakstīt.';
  }

  @override
  String accountWrongApp(String service) {
    return '$service nepieņem šo SkyStream versiju. Var palīdzēt atjaunināšana.';
  }

  @override
  String get accountNotKept =>
      'Šī ierīce nevarēja saglabāt pierakstīšanās datus, tāpēc konts nav saistīts.';

  @override
  String get accountNoOwnBrowser =>
      'Neizdevās palaist SkyStream iebūvēto pārlūku.';

  @override
  String get accountNoOwnBrowserWindows =>
      'Neizdevās palaist SkyStream iebūvēto pārlūku. Sistēmā Windows 10 tam nepieciešams Microsoft WebView2 Runtime.';

  @override
  String accountNotConnectedTitle(String service) {
    return 'Neizdevās saistīt $service kontu';
  }

  @override
  String accountIsConnected(String service) {
    return '$service konts ir saistīts.';
  }

  @override
  String get accountDisconnect => 'Atsaistīt';

  @override
  String accountDisconnectAsk(String service) {
    return 'Vai atsaistīt $service kontu?';
  }

  @override
  String accountDisconnectBody(String service) {
    return 'Noskatītais paliks pakalpojumā $service.';
  }

  @override
  String accountDisconnectWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count skatījumi vēl nav nosūtīti un tiks zaudēti.',
      one: '$count skatījums vēl nav nosūtīts un tiks zaudēts.',
      zero: '$count skatījumi vēl nav nosūtīti un tiks zaudēti.',
    );
    return '$_temp0';
  }

  @override
  String accountEndedTitle(String service) {
    return '$service pierakstīšanās sesija ir beigusies';
  }

  @override
  String accountStuckTitle(String service) {
    return 'SkyStream nevar nolasīt $service pierakstīšanās datus';
  }

  @override
  String accountRenewBody(String service) {
    return 'Pierakstieties vēlreiz, lai turpinātu sinhronizēt skatīto. Ja kontu atsaistīsiet, noskatītais paliks pakalpojumā $service.';
  }

  @override
  String accountRenewWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count skatījumi vēl nav nosūtīti. Atsaistot kontu, tie tiks zaudēti.',
      one:
          '$count skatījums vēl nav nosūtīts. Atsaistot kontu, tas tiks zaudēts.',
      zero:
          '$count skatījumi vēl nav nosūtīti. Atsaistot kontu, tie tiks zaudēti.',
    );
    return '$_temp0';
  }

  @override
  String get accountRenew => 'Pierakstīties vēlreiz';

  @override
  String get playerTooHeavy => 'Šis video šai ierīcei ir pārāk prasīgs.';

  @override
  String playerTooHeavyLighter(String options, String tab) {
    return 'Šis video šai ierīcei ir pārāk prasīgs. Mazāk prasīgi: $options › $tab';
  }

  @override
  String get playerReasonNotSafe =>
      'savienojums nav drošs, pārbaudiet ierīces datumu un laiku';

  @override
  String get playerReasonLinkGone => 'saite vairs nedarbojas';

  @override
  String get playerPanelSourceSoftware => 'Programmatiska dekodēšana';

  @override
  String get playerPanelSourceChecked => 'Verifikācija vietnē izdevās';

  @override
  String get playerPanelAudioUnread => 'Neizdevās nolasīt audio celiņus';

  @override
  String get playerPanelAudioDelayKept => 'Saglabāta šim nosaukumam';

  @override
  String get playerPanelTrackForced => 'Piespiedu';

  @override
  String get playerPanelTrackSdh => 'SDH';

  @override
  String get playerPanelTrackCommentary => 'Ar komentāriem';

  @override
  String get playerPanelSubtitleFailed => 'Neizdevās ielādēt · Mēģināt vēlreiz';

  @override
  String get playerPanelSubtitleUnread => 'Neizdevās nolasīt subtitrus';

  @override
  String get playerPanelSubtitleNoEpisode => 'Šīs sērijas failā nav';

  @override
  String get playerPanelSubtitleNoPicker =>
      'Šajā ierīcē nav lietotnes failu izvēlei';

  @override
  String get playerPanelSubtitleSecond => 'Otri subtitri';

  @override
  String get playerSearchAllLanguages => 'Visas valodas';

  @override
  String get playerStyleStyled => 'Stilizēti subtitri';

  @override
  String get playerStyleAsMade => 'Autora stils';

  @override
  String get playerStyleMine => 'Mans stils';

  @override
  String get playerStatsEngine => 'Dzinējs';

  @override
  String get playerStatsPicture => 'Attēls';

  @override
  String get playerStatsVideo => 'Video';

  @override
  String get playerStatsHardware => 'aparatūra';

  @override
  String get playerStatsSoftware => 'programmatūra';

  @override
  String get playerStatsBuffer => 'Buferis';

  @override
  String get playerStatsDropped => 'Izlaistie kadri';

  @override
  String get playerStatsRow => 'Atskaņošanas statistika';

  @override
  String get playerStatsRowLine =>
      'Virs filmas tiek rādīts dekoders, bitu pārraides ātrums, buferis un izlaistie kadri';

  @override
  String get playerSeekPicturesRow => 'Attēli virs norises joslas';

  @override
  String get playerSubtitleLanguageAuto =>
      'Lietotnes valoda vai angļu valoda, ja tādu subtitru nav';

  @override
  String playerStartupTrying(String source) {
    return 'Tiek izmēģināts: $source';
  }

  @override
  String get playerStartupChecking => 'Tiek pārbaudīti avoti…';

  @override
  String get playerStartupHeld => 'Izvēlieties avotu';

  @override
  String get playerStartupChooseFile => 'Izvēlieties failu';

  @override
  String playerStartupFiles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count faili',
      one: '$count fails',
      zero: '$count failu',
    );
    return '$_temp0';
  }

  @override
  String get playerStartupTryAgain => 'Mēģināt vēlreiz';

  @override
  String get playerStartupElsewhere => 'Atvērt citā atskaņotājā';

  @override
  String playerStartupElsewhereIn(String player) {
    return 'Atvērt atskaņotājā $player';
  }

  @override
  String playerStartupElsewhereLost(String player, String headers) {
    return 'Atskaņotājs $player nevar nosūtīt galvenes ($headers), kas šim avotam var būt vajadzīgas.';
  }

  @override
  String playerStartupElsewhereOver(String player) {
    return 'Atskaņotājs $player sāks no sākuma.';
  }

  @override
  String playerStartupElsewhereMissing(String player) {
    return 'Atskaņotāja $player šajā ierīcē nav.';
  }

  @override
  String playerStartupElsewhereFailed(String player) {
    return 'Atskaņotājs $player neatvēra saiti.';
  }

  @override
  String get nuvioSearchForStreams => 'Meklēt avotus';

  @override
  String get stremioSearchAddons => 'Meklēt papildinājumos';

  @override
  String sourcesDebridSending(String service) {
    return 'Magnet saite tiek nosūtīta uz $service…';
  }

  @override
  String get sourcesDebridReading => 'Tiek nolasīts torrenta saturs…';

  @override
  String sourcesDebridPreparing(String service) {
    return '$service: notiek sagatavošana…';
  }

  @override
  String sourcesDebridFetching(String service, int percent) {
    return '$service: lejupielādēti $percent%';
  }

  @override
  String get sourcesDebridUnlocking => 'Tiek atbloķēta tiešā saite…';

  @override
  String get titleForgetFailed => 'Neizdevās noņemt šo nosaukumu no vēstures';

  @override
  String get titleStillLoading => 'Vēl notiek ielāde, ilgāk nekā parasti.';

  @override
  String get titleOpening => 'Notiek atvēršana…';

  @override
  String get titleBookmarked => 'Ir grāmatzīmēs';

  @override
  String get titleNameCopied => 'Nokopēts';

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
    return '$season. sezonas $number. sērija';
  }

  @override
  String get titleNextEpisode => 'Nākamā sērija';

  @override
  String titleAirsIn(String episode) {
    return '$episode · līdz pārraidei';
  }

  @override
  String get titleAiringNow => 'Pašlaik ēterā';

  @override
  String titleDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days dienas',
      one: '$days diena',
      zero: '$days dienu',
    );
    return '$_temp0';
  }

  @override
  String titleHours(int hours) {
    return '$hours h';
  }

  @override
  String get titleSortAscending => 'Sēriju secība: augoša';

  @override
  String get titleSortDescending => 'Sēriju secība: dilstoša';

  @override
  String titleSpokenRange(int from, int to) {
    return 'No $from. līdz $to. sērijai';
  }

  @override
  String titleChangeRange(String episodes) {
    return '$episodes, mainīt diapazonu';
  }

  @override
  String titlePlaySpecial(String label, int episode) {
    return '$label $episode. īpašo sēriju';
  }

  @override
  String titleSpecialNumber(int episode) {
    return '$episode. īpašā sērija';
  }

  @override
  String get titleMarkWatched => 'Atzīmēt kā noskatītu';

  @override
  String get titleMarkUnwatched => 'Atzīmēt kā nenoskatītu';

  @override
  String get titleMarkUpTo => 'Atzīmēt kā noskatītas līdz šai ieskaitot';

  @override
  String titleMarkedWatched(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString sērijas atzīmētas kā noskatītas',
      one: '$countString sērija atzīmēta kā noskatīta',
      zero: '$countString sērijas atzīmētas kā noskatītas',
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
      other: '$countString sērijas atzīmētas kā nenoskatītas',
      one: '$countString sērija atzīmēta kā nenoskatīta',
      zero: '$countString sērijas atzīmētas kā nenoskatītas',
    );
    return '$_temp0';
  }

  @override
  String titleUndoMarks(String what) {
    return 'Atsaukt: $what';
  }

  @override
  String titleUndoIsAbove(String what) {
    return '$what. Poga “Atsaukt” ir virs sērijām.';
  }

  @override
  String get titleMarksUndone => 'Atsaukts';

  @override
  String get titleUndoFailed => 'Neizdevās atsaukt. Mēģiniet vēlreiz.';

  @override
  String titleMarkNoSeason(String season) {
    return 'Neizdevās ielādēt: $season. Nekas netika atzīmēts.';
  }

  @override
  String get titleMarksNotSaved => 'Neizdevās saglabāt. Nekas netika atzīmēts.';

  @override
  String titleLoadingSeason(String season) {
    return 'Notiek ielāde: $season…';
  }

  @override
  String get titleSelectEpisodes => 'Atlasīt sērijas';

  @override
  String get titleSelectThis => 'Atlasīt';

  @override
  String titleSelectedCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Atlasīts: $countString';
  }

  @override
  String get titleSelectAll => 'Atlasīt visu';

  @override
  String titleSelectWhole(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Visas: $countString';
  }

  @override
  String get titleSelectSeasons => 'Visas sezonas';

  @override
  String get titleStopSelecting => 'Beigt atlasi';

  @override
  String get titleUnwatched => 'Nenoskatīts';

  @override
  String titleSelectNoSeason(String season) {
    return 'Neizdevās ielādēt: $season. Nekas vairāk netika atlasīts.';
  }

  @override
  String get titleFiller => 'Fillers';

  @override
  String get titleRecap => 'Kopsavilkuma sērija';

  @override
  String get titleSkipFiller => 'Izlaist fillera sērijas';

  @override
  String get titleSkipFillerLine => 'Filleri un kopsavilkumi';

  @override
  String get titleCast => 'Lomās';

  @override
  String titleCastVoice(String name) {
    return 'Balss: $name';
  }

  @override
  String get titleTrailers => 'Treileri un citi video';

  @override
  String get titleTrailer => 'Treileris';

  @override
  String titleTrailerNumber(int number) {
    return '$number. treileris';
  }

  @override
  String titleSourcesHaving(int having, int asked) {
    String _temp0 = intl.Intl.pluralLogic(
      asked,
      locale: localeName,
      other: '$asked sniedzējiem',
      one: '$asked sniedzēja',
      zero: '$asked sniedzējiem',
    );
    return '$having no $_temp0';
  }

  @override
  String titleSourcesSearched(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Meklēts pie $count sniedzējiem',
      one: 'Meklēts pie $count sniedzēja',
      zero: 'Meklēts pie $count sniedzējiem',
    );
    return '$_temp0';
  }

  @override
  String titleSourcesUnanswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sniedzēji neatbildēja',
      one: '$count sniedzējs neatbildēja',
      zero: '$count sniedzēji neatbildēja',
    );
    return '$_temp0';
  }

  @override
  String get titleSourcesSearching =>
      'Notiek meklēšana pie jūsu pakalpojumu sniedzējiem';

  @override
  String get titleMoreLikeThis => 'Līdzīgs saturs';

  @override
  String get nuvioChooseEpisode => 'Izvēlēties sēriju';

  @override
  String nuvioScraperCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count skrāperi',
      one: '$count skrāperis',
      zero: '$count skrāperu',
    );
    return '$_temp0';
  }

  @override
  String stremioSearchAddonsForEpisode(int season, int episode) {
    return 'Meklēt papildinājumos: S$season E$episode';
  }

  @override
  String stremioAddonCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count papildinājumi',
      one: '$count papildinājums',
      zero: '$count papildinājumu',
    );
    return '$_temp0';
  }

  @override
  String sourcesCountNotSaved(int count, int others) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count avoti',
      one: '$count avots',
      zero: '$count avotu',
    );
    return '$_temp0, nevar saglabāt: $others';
  }

  @override
  String get titleTorrentsStay =>
      'Šajā ierīcē torrenti tiek atskaņoti iebūvētajā atskaņotājā.';

  @override
  String titleTorrentRefused(String player) {
    return 'Sistēma neļāva SkyStream darboties fonā aiz atskaņotāja $player, tāpēc tika izmantots iebūvētais atskaņotājs.';
  }

  @override
  String titleTorrentUnclear(String player) {
    return 'Šajā torrentā ir vairāki video, un atskaņotājs $player nevar jautāt, kuru atskaņot, tāpēc tika izmantots iebūvētais atskaņotājs.';
  }

  @override
  String get sourcesByHand => 'Meklēt manuāli';

  @override
  String get sourcesByHandHelp =>
      'Ievadiet nosaukumu vai TMDB ID. Atkārtota meklēšana notiks tikai Nuvio skrāperos.';

  @override
  String get sourcesByHandField => 'Nosaukums vai TMDB ID';

  @override
  String get sourcesByHandNeedsKey =>
      'Bez TMDB atslēgas darbojas tikai ID, piemēram, tmdb:603.';

  @override
  String get sourcesByHandImdbNeedsKey =>
      'IMDb ID nepieciešama TMDB atslēga. TMDB ID darbojas bez tās.';

  @override
  String get sourcesByHandIsFilm => 'Tā ir filmas adrese, bet šis ir seriāls.';

  @override
  String get sourcesByHandIsSeries => 'Tā ir seriāla adrese, bet šī ir filma.';

  @override
  String get sourcesByHandFailed => 'TMDB neatbildēja. ID tik un tā darbojas.';

  @override
  String sourcesByHandId(String id) {
    return 'TMDB ID $id';
  }

  @override
  String get sourcesByHandReset => 'Atiestatīt';

  @override
  String sourcesSearchingFor(String title) {
    return 'Meklēšana: $title';
  }

  @override
  String get titleFindStreams => 'Doties uz avotiem';

  @override
  String get titleDirectLinks => 'Citi avoti';

  @override
  String get titleDirectFromScrapers =>
      'Avoti atrasti pēc TMDB ID, labākie vispirms.';

  @override
  String get titleDirectFromAddons =>
      'No jūsu papildinājumiem, labākie vispirms.';

  @override
  String get titleDirectFromBoth =>
      'No jūsu papildinājumiem un skrāperiem, labākie vispirms.';

  @override
  String get titleStreamsFromAddons =>
      'Avoti no jūsu ieslēgtajiem papildinājumiem';

  @override
  String get titleNoAddonHasIt =>
      'Nevienam no jūsu papildinājumiem nav avotu šim nosaukumam.';

  @override
  String get titleNoDirectNotLinked =>
      'Šis anime nosaukums nav saistīts ar TMDB, tāpēc citus avotus nevar atrast.';

  @override
  String get titleNoDirectNeedsKey =>
      'Lietotnei nav TMDB atslēgas, tāpēc citus avotus nevar atrast.';

  @override
  String get titleNoDirectKeyRefused =>
      'TMDB noraidīja atslēgu, tāpēc citus avotus nevar atrast.';

  @override
  String get titleNoDirectUnreachable =>
      'TMDB neatbild, tāpēc citus avotus nevar atrast.';

  @override
  String get titleDetailRelease => 'Izdošanas gads';

  @override
  String get titleDetailAwards => 'Balvas';

  @override
  String get titleDetailAddon => 'Papildinājums';

  @override
  String get titleDetailImdbId => 'IMDb ID';

  @override
  String get titleStatusRumored => 'Baumas';

  @override
  String get titleStatusPlanned => 'Plānots';

  @override
  String get titleStatusInProduction => 'Uzņemšanā';

  @override
  String get titleStatusPostProduction => 'Pēcapstrādē';

  @override
  String get titleStatusReleased => 'Iznākusi';

  @override
  String get titleStatusReturning => 'Būs turpinājums';

  @override
  String get titleStatusEnded => 'Noslēdzies';

  @override
  String get titleStatusPilot => 'Pilotsērija';

  @override
  String get titleStatusNotReleased => 'Vēl nav iznācis';

  @override
  String get titleStatusOnHiatus => 'Pārtraukumā';

  @override
  String titleCreditDirector(String names) {
    return 'Režisors: $names';
  }

  @override
  String titleCreditCreator(String names) {
    return 'Autors: $names';
  }

  @override
  String titleCreditWriter(String names) {
    return 'Scenārists: $names';
  }

  @override
  String titleNamesAndOthers(String names, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$names un vēl $count',
      one: '$names un vēl $count',
      zero: '$names un vēl $count',
    );
    return '$_temp0';
  }

  @override
  String get downloadIsQueued => 'Lejupielāde ir rindā';

  @override
  String get downloadIsStarting => 'Lejupielāde tiek sākta';

  @override
  String downloadIsRunning(String percent) {
    return 'Lejupielāde: $percent';
  }

  @override
  String get downloadIsPaused => 'Lejupielāde pauzēta';

  @override
  String get downloadIsWaiting => 'Lejupielāde gaida';

  @override
  String downloadPercentSpoken(int percent) {
    final intl.NumberFormat percentNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String percentString = percentNumberFormat.format(percent);

    String _temp0 = intl.Intl.pluralLogic(
      percent,
      locale: localeName,
      other: '$percentString procenti',
      one: '$percentString procents',
      zero: '$percentString procentu',
    );
    return '$_temp0';
  }

  @override
  String get titleDetailWriter => 'Scenārists';

  @override
  String get titleProduction => 'Studijas';

  @override
  String titleTagline(String tagline) {
    return '“$tagline”';
  }

  @override
  String get titleSelectSource => 'Izvēlēties avotu';

  @override
  String get titleDownloadChecking => 'Notiek pārbaude…';

  @override
  String get titleDownloadSizeUnknown => 'Izmērs nav zināms';

  @override
  String get titleDownloadToUsual => 'Tiks saglabāts jūsu lejupielāžu mapē';

  @override
  String titleDownloadToFolder(String folder) {
    return 'Tiks saglabāts mapē $folder';
  }

  @override
  String get titleDownloadToApp => 'Tiks saglabāts lietotnes SkyStream failos';

  @override
  String get titleDownloadNone => 'Nevienu no šiem avotiem nevar saglabāt.';

  @override
  String get titleDownloadBegun => 'Lejupielāde sākta';

  @override
  String titleDownloadMore(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Pēc tam vēl $countString sērijas, katra no līdzīga avota',
      one: 'Pēc tam vēl $countString sērija no līdzīga avota',
      zero: 'Pēc tam vēl $countString sērijas, katra no līdzīga avota',
    );
    return '$_temp0';
  }

  @override
  String titleDownloadFirstOf(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Pirmā no $countString';
  }

  @override
  String titleDownloadsBegun(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Tiek lejupielādētas $countString sērijas',
      one: 'Tiek lejupielādēta $countString sērija',
      zero: 'Tiek lejupielādētas $countString sērijas',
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

    return 'Lejupielādēm pievienotās sērijas: tikai $countString no $totalString.';
  }

  @override
  String get titleDownloadOpenSettings => 'Ierīces iestatījumi';

  @override
  String get titleNoEpisodesNotLinked =>
      'Šis anime nosaukums nav saistīts ar TMDB, tāpēc sēriju sarakstu nevar parādīt.';

  @override
  String get titleNoEpisodesNeedsKey =>
      'Lietotnei nav TMDB atslēgas, tāpēc sēriju sarakstu nevar parādīt.';

  @override
  String get titleNoEpisodesKeyRefused =>
      'TMDB noraidīja atslēgu, tāpēc sēriju sarakstu nevar parādīt.';

  @override
  String get titleNoEpisodesUnreachable =>
      'TMDB neatbild, tāpēc sēriju sarakstu nevar parādīt.';

  @override
  String get titleCopyOutOfReach =>
      'Lejupielādētā kopija nav sasniedzama. Vai karte vai disks ir pievienots?';

  @override
  String get titleSelectEpisode => 'Izvēlēties sēriju';

  @override
  String get playerReasonLinkNotRenewed =>
      'saites derīgums ir beidzies, un to neizdevās atjaunot';

  @override
  String get extFilesMissing => 'Trūkst failu';

  @override
  String get extFaultEmpty => 'Ievadiet adresi vai kodu';

  @override
  String get extFaultEmptyAddress => 'Ievadiet adresi';

  @override
  String get extFaultBadAddress => 'Tā nav ne tīmekļa adrese, ne kods';

  @override
  String get extFaultNoAddress => 'Tā nav tīmekļa adrese';

  @override
  String get extFaultUnknownCode =>
      'Nav repozitorija ar šādu kodu. Pārbaudiet, vai tas ir uzrakstīts pareizi.';

  @override
  String get extFaultCodeServiceBusy =>
      'Kodu pakalpojums ir aizņemts. Mēģiniet vēlreiz pēc minūtes vai ievadiet paša repozitorija adresi.';

  @override
  String extFaultWebPage(String what) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'Šajā adresē ir tīmekļa lapa. Papildinājuma adrese ved uz failu, bieži uz manifest.json.',
      'other': 'Šajā adresē ir tīmekļa lapa. Repozitorija adrese ved uz failu, kura nosaukums bieži beidzas ar .json.',
    });
    return '$_temp0';
  }

  @override
  String extFaultNotARepository(String what) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'Šajā adresē ir fails, taču tas nav papildinājums',
      'other': 'Šajā adresē ir fails, taču tas nav repozitorijs',
    });
    return '$_temp0';
  }

  @override
  String get extFaultBroken =>
      'Fails ir bojāts, un to nevar nolasīt. To var salabot tikai tā īpašnieks.';

  @override
  String get extFaultChangedKind =>
      'Šajā adresē tagad ir kaut kas cits nekā iepriekš. Noņemiet to un pēc tam pievienojiet vēlreiz.';

  @override
  String get extFollowAgain =>
      'Šajā adresē tagad ir viens repozitorijs, nevis to saraksts. Pārtrauciet tai sekot un pievienojiet to vēlreiz.';

  @override
  String get extFaultEmptyList => 'Sarakstā nav nekā, ko instalēt';

  @override
  String extFaultTooMany(String count) {
    return 'Sarakstā ir vairāk, nekā šī lietotne spēj apstrādāt (ne vairāk kā $count)';
  }

  @override
  String extFaultNoHost(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': 'Neizdevās atrast $host. Pārbaudiet savienojumu un adresi.',
      'other': 'Šo adresi neizdevās atrast. Pārbaudiet to un savienojumu.',
    });
    return '$_temp0';
  }

  @override
  String extFaultNoConnection(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes':
          'Neizdevās izveidot savienojumu ar $host. Pārbaudiet savienojumu vai mēģiniet vēlāk.',
      'other':
          'Neizdevās izveidot savienojumu. Pārbaudiet to vai mēģiniet vēlāk.',
    });
    return '$_temp0';
  }

  @override
  String extFaultTimeout(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host pārāk ilgi neatbild. Vēlāk mēģiniet vēlreiz.',
      'other': 'Atbilde aizņem pārāk ilgu laiku. Vēlāk mēģiniet vēlreiz.',
    });
    return '$_temp0';
  }

  @override
  String extFaultInsecure(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes':
          'Savienojums ar $host nav drošs. Pārbaudiet ierīces datumu un laiku.',
      'other': 'Savienojums nav drošs. Pārbaudiet ierīces datumu un laiku.',
    });
    return '$_temp0';
  }

  @override
  String extFaultGithubProxy(String reason) {
    return '$reason Ja jūsu atrašanās vietā GitHub ir bloķēts, ieslēdziet “GitHub starpniekserveris”.';
  }

  @override
  String get extFaultNotFound => 'Šajā adresē nekā nav';

  @override
  String extFaultRefused(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host atsakās atbildēt šai lietotnei',
      'other': 'Serveris atsakās atbildēt šai lietotnei',
    });
    return '$_temp0';
  }

  @override
  String extFaultRateLimited(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host lūdz pagaidīt. Mēģiniet vēlreiz pēc dažām minūtēm.',
      'other': 'Serveris lūdz pagaidīt. Mēģiniet vēlreiz pēc dažām minūtēm.',
    });
    return '$_temp0';
  }

  @override
  String extFaultServerError(String known, String host, String number) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes':
          'Vietnē $host pašlaik ir problēma (kļūda $number). Mēģiniet vēlāk.',
      'other': 'Serverim pašlaik ir problēma (kļūda $number). Mēģiniet vēlāk.',
    });
    return '$_temp0';
  }

  @override
  String extFaultTooLarge(String size) {
    return 'Pārāk liels apjoms ielādei (ne vairāk kā $size)';
  }

  @override
  String get extFaultNoRoom =>
      'Jūsu repozitoriji kopā ir pārāk lieli. Vispirms noņemiet kādu no tiem.';

  @override
  String get extFaultBadDownload => 'Lejupielādētais fails ir bojāts';

  @override
  String get extFaultWrongPlugin =>
      'Lejupielādēts cits paplašinājums, nevis sarakstā norādītais, tāpēc tas netika instalēts';

  @override
  String get extFaultNameClash =>
      'Kāds instalēts paplašinājums izmanto tādu pašu mapes nosaukumu';

  @override
  String get extFaultReservedName =>
      'Šis nosaukums pieder lietotnei, tāpēc instalēt nevar';

  @override
  String get extFaultNoSpace => 'Šajā ierīcē vairs nav vietas';

  @override
  String get extFaultMemory =>
      'Nepieciešams vairāk operatīvās atmiņas, nekā šī ierīce var piešķirt';

  @override
  String get extFaultHung =>
      'Paplašinājums divreiz pārstāja atbildēt. Nākamais mēģinājums būs, kad lietotne tiks palaista no jauna.';

  @override
  String get extFaultLoadFailed => 'Nevar ielādēt';

  @override
  String extFaultLoadFailedWhy(String words) {
    return 'Nevar ielādēt: $words';
  }

  @override
  String get playerPipRowOn =>
      'Kad izejat no lietotnes, video turpinās mazā logā';

  @override
  String get playerPictureInPicture => 'Attēls attēlā';

  @override
  String get playerInPictureInPicture =>
      'Tiek atskaņots režīmā “Attēls attēlā”';

  @override
  String get playerBringPictureBack => 'Atgriezt attēlu šeit';

  @override
  String playerSpokenLeft(String time, String length) {
    return 'Atlicis: $time, kopā: $length';
  }

  @override
  String get playerShowTimeLeft => 'Rādīt atlikušo laiku';

  @override
  String get playerShowTimePlayed => 'Rādīt pagājušo laiku';

  @override
  String get playerAutoplayNextTitle => 'Atskaņot nākamo sēriju';

  @override
  String get playerAutoplayNextOn =>
      'Kad sērija beidzas, nākamā sākas automātiski';

  @override
  String get playerAutoplayNextOff =>
      'Nākamā sērija tiek piedāvāta, bet nesākas automātiski';

  @override
  String get settingsSkipFillerLine => 'Izlaiž anime fillerus un kopsavilkumus';

  @override
  String get playerBufferLength => 'Bufera ilgums';

  @override
  String playerBufferLengthUpTo(int minutes) {
    return 'Līdz $minutes min';
  }

  @override
  String get playerBufferLengthNote =>
      'Ilgāks buferis palīdz, ja savienojums ir nestabils. Noteicošā ir operatīvā atmiņa: jo labāks attēls, jo mazāk minūšu ietilpst.';

  @override
  String playerBufferLengthUpToHls(int minutes) {
    return 'Līdz $minutes min, HLS video līdz 2 min';
  }

  @override
  String get playerDecoder => 'Dekoders';

  @override
  String get playerDecoderAutoLine => 'Šai ierīcei piemērotākais';

  @override
  String get playerDecoderDeviceFirst => 'Vispirms ierīce';

  @override
  String get playerDecoderDeviceFirstLine =>
      'Lietotne dekodē to, ko nevar ierīce';

  @override
  String get playerDecoderAppFirst => 'Vispirms lietotne';

  @override
  String get playerDecoderAppFirstLine =>
      'Izmēģiniet, ja attēls ir bojāts. Enerģijas patēriņš ir lielāks';

  @override
  String get playerDecoderDeviceOnly => 'Tikai ierīce';

  @override
  String get playerDecoderDeviceOnlyLine =>
      'Tas, ko ierīce nevar dekodēt, netiek atskaņots';

  @override
  String get playerDecoderAppSound => 'Attēls – ierīce, skaņa – lietotne';

  @override
  String get playerDecoderAppSoundLine =>
      'Izmēģiniet, ja skaņas nav vai tā raustās';

  @override
  String get playerDecoderDeviceSound =>
      'Attēls – ierīce, skaņa – vispirms ierīce';

  @override
  String get playerDecoderDeviceSoundLine =>
      'Lietotne dekodē tikai to skaņu, ko nevar ierīce';

  @override
  String get playerDecoderSwitchOn =>
      'Video dekodē grafikas karte, un tas taupa enerģiju';

  @override
  String get playerDecoderSwitchOff =>
      'Video dekodē procesors. Tas var palīdzēt, ja attēls ir bojāts';

  @override
  String get playerNightMode => 'Nakts režīms';

  @override
  String get playerNightModeLine =>
      'Klusas balsis kļūst skaļākas, bet skaļas ainas – klusākas';

  @override
  String get playerNightModeNotHls =>
      'Klusas balsis kļūst skaļākas, bet skaļas ainas – klusākas, taču ne HLS video';

  @override
  String get playerPassthrough => 'Audio izvade bez apstrādes';

  @override
  String get playerPassthroughAutoLine =>
      'TV vai uztvērējs saņem oriģinālo skaņu, piemēram, Dolby, ja spēj to atskaņot';

  @override
  String get playerPassthroughOffLine =>
      'Skaņu dekodē šī ierīce. Izmēģiniet, ja neko nedzirdat';

  @override
  String get playerPassthroughNightMode =>
      'Netiek izmantota, kamēr ir ieslēgts nakts režīms';

  @override
  String get playerPassthroughAppSound =>
      'Netiek izmantota, kamēr skaņu dekodē lietotne';

  @override
  String get playerAdvanced => 'Lietpratējiem';

  @override
  String get playerToneMapping => 'Toņu kartēšana';

  @override
  String get playerToneMappingNote =>
      'Kā HDR video izskatās ekrānā bez HDR. Izmēģiniet citu, ja filmas ir pārāk tumšas vai pārāk bālas.';

  @override
  String get playerDeinterlace => 'Rindpārleces novēršana';

  @override
  String get playerDeinterlaceNote =>
      'Novērš smalkās līnijas, kas TV ierakstos redzamas kustībā.';

  @override
  String get playerBackgroundAudio => 'Turpināt atskaņošanu fonā';

  @override
  String get playerBackgroundAudioLine =>
      'Video skaņa ir dzirdama arī tad, kad atverat citu lietotni vai izslēdzat ekrānu';

  @override
  String get settingsCrashNotice => 'SkyStream negaidīti aizvērās.';

  @override
  String settingsCrashNoticeWay(String settings, String section, String page) {
    return 'Saglabāt pārskatu: $settings › $section › $page.';
  }

  @override
  String get settingsCrashNoticeShare => 'Kopīgot pārskatu';

  @override
  String get settingsCrashNoticeSave => 'Saglabāt pārskatu…';

  @override
  String get settingsResetAlso =>
      'Paliks lejupielādes, kā arī skatīšanās uzskaites un debrid pakalpojumu pierakstīšanās dati. Subtitru konti un jūsu API atslēgas tiks noņemtas no lietotnes.';

  @override
  String get settingsResetConfirm => 'Atiestatīt';

  @override
  String get settingsResetClearing => 'Notiek notīrīšana…';

  @override
  String get settingsResetDone =>
      'Iestatījumi, grāmatzīmes un vēsture ir notīrīti.';

  @override
  String get settingsResetRefused =>
      'Neizdevās atiestatīt. Nekas netika mainīts.';

  @override
  String get settingsResetNeedsRoom => 'Iespējams, jāatbrīvo vieta.';

  @override
  String get settingsResetPartly => 'Daļu datu neizdevās notīrīt.';

  @override
  String get settingsResetAgain =>
      'Restartējiet SkyStream un mēģiniet vēlreiz. Iespējams, jāatbrīvo vieta.';

  @override
  String get settingsFactoryStays =>
      'Pabeigtās lejupielādes paliks šajā ierīcē, taču SkyStream sarakstā to vairs nebūs. Kad viss būs pabeigts, SkyStream aizvērsies. Atveriet to vēlreiz, lai sāktu no jauna.';

  @override
  String get settingsFactorySure => 'Es saprotu, ka to nevar atsaukt';

  @override
  String get settingsFactoryStopped =>
      'Atiestatīšana apstājās. Nepabeigtās lejupielādes, iespējams, ir dzēstas, bet viss pārējais ir kā iepriekš. Atbrīvojiet vietu un mēģiniet vēlreiz.';

  @override
  String get settingsFactoryDownloads =>
      'Neizdevās dzēst nepabeigtās lejupielādes.';

  @override
  String get settingsFactoryDownloadsOff =>
      'Lejupielādes atkal darbosies pēc SkyStream restartēšanas.';

  @override
  String get settingsFactorySignIns =>
      'Neizdevās dzēst pierakstīšanās datus: sistēmas paroļu glabātuve ir bloķēta vai neatbild.';

  @override
  String get settingsFactoryRest => 'Dzēst pārējo';

  @override
  String get settingsFactoryRefused =>
      'Android neļāva SkyStream dzēst savus datus. To var izdarīt Android iestatījumos, lietotnes lapā: “Krātuve”, pēc tam “Notīrīt datus”.';

  @override
  String get settingsFactoryOpenSettings => 'Android iestatījumi';

  @override
  String get settingsFactoryDone =>
      'Gatavs. Atveriet SkyStream vēlreiz, lai sāktu no jauna.';

  @override
  String get settingsFactoryUnfinished =>
      'SkyStream vēl nevarēja visu dzēst. Iespējams, kāds fails joprojām ir atvērts citā lietotnē.';

  @override
  String get settingsResetOnly => 'Atiestatīt iestatījumus';

  @override
  String get settingsResetOnlyLine =>
      'Tiks atjaunoti noklusējuma iestatījumi, un kopā ar iestatījumiem saglabātie pierakstīšanās dati tiks noņemti. Viss pārējais paliks.';

  @override
  String get settingsSearch => 'Meklēt iestatījumos';

  @override
  String get settingsLogs => 'Žurnāls';

  @override
  String get settingsLogsNote =>
      'Lietotnes nesen paveiktais, jaunākais vispirms. Tas ir arī pārskatā kopā ar nesenajām avārijām un informāciju par ierīci. Tajā var būt satura, vietņu un mapju nosaukumi; paroles un atslēgas tiek izņemtas.';

  @override
  String get settingsLogsEmpty => 'Žurnālā vēl nav ierakstu.';

  @override
  String get settingsReportSaveAs => 'Saglabāt…';

  @override
  String get settingsReportSave => 'Saglabāt pārskatu';

  @override
  String get settingsReportSaveLine => 'Teksta fails mapē Download/Skystream';

  @override
  String settingsReportSaved(String file) {
    return 'Saglabāts kā $file';
  }

  @override
  String get settingsReportFailed => 'Neizdevās izveidot pārskatu.';

  @override
  String get settingsReportNotAllowed =>
      'SkyStream nevar šeit rakstīt failus. Atļaujiet to ierīces iestatījumos.';

  @override
  String settingsLicenceCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count licences',
      one: '$count licence',
      zero: '$count licenču',
    );
    return '$_temp0';
  }

  @override
  String get settingsPoweredByFlutter => 'Izveidots ar Flutter';

  @override
  String get settingsLicencesUnread => 'Neizdevās nolasīt licences.';

  @override
  String get settingsStorage => 'Krātuve un atiestatīšana';

  @override
  String get settingsCacheNotCleared => 'Daļu kešatmiņas neizdevās notīrīt.';

  @override
  String updateYouHave(String version) {
    return 'Jūsu versija: $version';
  }

  @override
  String get updateWhatsNew => 'Jaunumi';

  @override
  String get updateHide => 'Paslēpt';

  @override
  String get updateHideLine =>
      '“Atpakaļ” paslēps šo logu. Lejupielāde turpināsies.';

  @override
  String updateReady(String version) {
    return 'SkyStream versija $version ir gatava instalēšanai.';
  }

  @override
  String updateReadyWay(String settings, String about) {
    return 'Lai instalētu, atveriet $settings › $about.';
  }

  @override
  String get updateNotAllowed =>
      'SkyStream vēl nav atļauts instalēt lietotnes. Atļaujiet to un mēģiniet vēlreiz.';

  @override
  String get updateNotOpened => 'Instalētājs netika atvērts. Mēģiniet vēlreiz.';

  @override
  String get updateGone =>
      'Lejupielādētā faila vairs nav. Lejupielādējiet to vēlreiz.';

  @override
  String get updateStopped => 'Lejupielāde apstājās. Mēģiniet vēlreiz.';

  @override
  String get updateNoNetwork =>
      'Neizdevās lejupielādēt atjauninājumu: nav tīkla.';

  @override
  String get updateDamaged => 'Saņemtais fails ir bojāts. Mēģiniet vēlreiz.';

  @override
  String updateNoRoom(String size) {
    return 'Nepietiek vietas: atjauninājumam vajag $size.';
  }

  @override
  String get updateNoFile => 'Šajā laidienā nav faila jūsu ierīcei.';

  @override
  String get updateOpenPage => 'Atvērt laidiena lapu';

  @override
  String updateUpToDate(String when) {
    return 'Jaunākā versija · pārbaudīts: $when';
  }

  @override
  String updateIsAvailable(String version) {
    return 'Pieejama SkyStream versija $version';
  }

  @override
  String updateComing(String percent) {
    return 'Lejupielāde · $percent';
  }

  @override
  String get updateReadyLine => 'Gatavs instalēšanai';

  @override
  String get updateChecking => 'Notiek pārbaude…';

  @override
  String get updateNeverChecked => 'Vēl nav pārbaudīts';

  @override
  String get updateCheckNoNetwork => 'Neizdevās pārbaudīt: nav tīkla';

  @override
  String get updateCheckNoAnswer => 'Neizdevās pārbaudīt: GitHub neatbildēja';

  @override
  String get updateCheckTooMany =>
      'Neizdevās pārbaudīt: pārāk daudz pieprasījumu. Vēlāk mēģiniet vēlreiz.';

  @override
  String get updateCheckUnread =>
      'Neizdevās pārbaudīt: GitHub atbildi nevarēja nolasīt';

  @override
  String get providersAllOff => 'Jūsu pakalpojumu sniedzēji ir izslēgti';

  @override
  String get providersAllOffBody => 'Ieslēdziet kādu sadaļā “Paplašinājumi”.';

  @override
  String get playerKeepRunningChannel => 'Torrenti citā atskaņotājā';

  @override
  String get playerKeepRunningTitle => 'SkyStream turpina darboties';

  @override
  String get playerKeepRunningText =>
      'Otrs atskaņotājs saņem video no šejienes. “Apturēt” to apturēs arī tur.';

  @override
  String get playerKeepRunningStop => 'Apturēt';

  @override
  String extFaultOtherSystem(String what, String system, String page) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'Šis ir $system papildinājums. Pievienojiet to sadaļā “$page”.',
      'other': 'Šis ir $system repozitorijs. Pievienojiet to sadaļā “$page”.',
    });
    return '$_temp0';
  }

  @override
  String get extHubChecking => 'Notiek pārbaude…';

  @override
  String extHubCheckingOf(int done, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: 'Repozitorijs $done/$total: notiek pārbaude…',
      one: 'Repozitorijs $done/$total: notiek pārbaude…',
      zero: 'Repozitorijs $done/$total: notiek pārbaude…',
    );
    return '$_temp0';
  }

  @override
  String extHubUpdating(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Tiek atjaunināti $count sniedzēji…',
      one: 'Tiek atjaunināts $count sniedzējs…',
      zero: 'Tiek atjaunināti $count sniedzēji…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOffline => 'Bezsaistē · sniedzēji darbojas';

  @override
  String extHubAttention(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Nepieciešama rīcība: $count',
      one: 'Nepieciešama rīcība: $count',
      zero: 'Nepieciešama rīcība: $count',
    );
    return '$_temp0';
  }

  @override
  String extHubNotCheckedOne(String name) {
    return 'Neizdevās pārbaudīt: $name';
  }

  @override
  String extHubNotCheckedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Neizdevās pārbaudīt $count repozitorijus',
      one: 'Neizdevās pārbaudīt $count repozitoriju',
      zero: 'Neizdevās pārbaudīt $count repozitorijus',
    );
    return '$_temp0';
  }

  @override
  String extHubUpdated(int count) {
    return 'atjaunināti: $count';
  }

  @override
  String get extHubUpToDate => 'Atjauninājumu nav';

  @override
  String get extHubAutomatic => 'Automātiska atjaunināšana';

  @override
  String get extNotChecked => 'Vēl nav pārbaudīts';

  @override
  String extChecked(String when) {
    return 'pārbaudīts $when';
  }

  @override
  String get extAgoNow => 'tikko';

  @override
  String extAgoMinutes(int count) {
    return 'pirms $count min';
  }

  @override
  String extAgoHours(int count) {
    return 'pirms $count h';
  }

  @override
  String extAgoDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'pirms $count dienām',
      one: 'pirms $count dienas',
      zero: 'pirms $count dienām',
    );
    return '$_temp0';
  }

  @override
  String get extRowInstalling => 'Notiek instalēšana…';

  @override
  String extRowUpdatingTo(String version) {
    return 'Notiek atjaunināšana uz $version…';
  }

  @override
  String get extRowUpdating => 'Notiek atjaunināšana…';

  @override
  String get extRowRemoving => 'Notiek noņemšana…';

  @override
  String get extRowLoading => 'Notiek ielāde…';

  @override
  String get extRowInstallFailed => 'Neizdevās instalēt';

  @override
  String extRowUpdateFailedTo(String version) {
    return 'Neizdevās atjaunināt uz $version';
  }

  @override
  String get extRowUpdateFailed => 'Neizdevās atjaunināt';

  @override
  String get extRowRemoveFailed => 'Neizdevās noņemt';

  @override
  String extRowUpdatedTo(String version) {
    return 'Atjaunināts uz $version';
  }

  @override
  String get extRowUpdated => 'Atjaunināts';

  @override
  String get extRowRemoved => 'Noņemts';

  @override
  String extRowNewer(String version) {
    return 'Pieejama versija $version';
  }

  @override
  String extCheckRunning(String host) {
    return 'Notiek verifikācija vietnē $host…';
  }

  @override
  String extCheckUnreachable(String host) {
    return '$host neatbild';
  }

  @override
  String extCheckBlocked(String host) {
    return '$host bloķē šo lietotni';
  }

  @override
  String extCheckElsewhere(String host) {
    return '$host novirza uz citu vietni';
  }

  @override
  String extCheckNotCleared(String host) {
    return '$host joprojām prasa verifikāciju';
  }

  @override
  String get extCheckOutdated => 'Nepieciešams jaunāks Android System WebView';

  @override
  String extCheckRefused(String host) {
    return '$host joprojām noraida šo lietotni';
  }

  @override
  String extCheckKeepsAsking(String host) {
    return '$host atkārtoti prasa verifikāciju';
  }

  @override
  String get extInstallCopy => 'Instalēt šo kopiju';

  @override
  String extInstallNamed(String name) {
    return 'Instalēt: $name';
  }

  @override
  String extInstallCopyNamed(String name) {
    return 'Instalēt šo kopiju: $name';
  }

  @override
  String get extNotInAnyRepository => 'Nav nevienā repozitorijā';

  @override
  String get extBadgeDown => 'Nedarbojas';

  @override
  String get extBadgeSlow => 'Lēns';

  @override
  String get extBadgeBeta => 'Beta';

  @override
  String get extBadgeNew => 'Jaunums';

  @override
  String extCountProviders(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString sniedzēji',
      one: '$countString sniedzējs',
      zero: '$countString sniedzēju',
    );
    return '$_temp0';
  }

  @override
  String extCountInstalled(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'instalēti: $countString';
  }

  @override
  String extCountNew(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'jauni: $countString';
  }

  @override
  String get extRepoEmpty => 'Saraksts ir tukšs';

  @override
  String get extRepoFailed => 'Neizdevās ielādēt';

  @override
  String extRepoFrom(String name) {
    return 'No kolekcijas $name';
  }

  @override
  String extCollectionFollows(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Tiek sekots $countString repozitorijiem',
      one: 'Tiek sekots $countString repozitorijam',
      zero: 'Tiek sekots $countString repozitorijiem',
    );
    return '$_temp0';
  }

  @override
  String get extSectionListed => 'Repozitorijos';

  @override
  String extSearchHint(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Meklēt sniedzējus ($countString)',
      one: 'Meklēt sniedzējus ($countString)',
      zero: 'Meklēt sniedzējus ($countString)',
    );
    return '$_temp0';
  }

  @override
  String extNoMatch(String query) {
    return 'Vaicājumam “$query” neatbilst neviens sniedzējs';
  }

  @override
  String get extNothingInstalled =>
      'Vēl nekas nav instalēts. Atveriet kādu no tālāk redzamajiem repozitorijiem, lai instalētu pakalpojumu sniedzējus.';

  @override
  String get extFirstRunTitle =>
      'Pievienojiet repozitoriju, lai iegūtu pakalpojumu sniedzējus';

  @override
  String get extFirstRunBody =>
      'Repozitoriju sarakstos ir pakalpojumu sniedzēji, kurus varat instalēt. Ielīmējiet adresi vai ievadiet kodu.';

  @override
  String get extAddRepository => 'Pievienot repozitoriju';

  @override
  String get refreshRepository => 'Atsvaidzināt';

  @override
  String extensionSystemOff(String system) {
    return '$system atbalsts ir izslēgts';
  }

  @override
  String extFormSubtitle(String version) {
    return 'Iestatījumi · versija $version';
  }

  @override
  String get extFormProviders => 'Pakalpojumu sniedzēji';

  @override
  String get extFormNoneOn => 'Neviens pakalpojumu sniedzējs nav ieslēgts';

  @override
  String get extFormAddress => 'Vietnes adrese';

  @override
  String get extFormAddressOwn => 'Paplašinājuma noklusējuma adrese';

  @override
  String get extFormAddressOther => 'Cita adrese…';

  @override
  String get extFormNothing => 'Šeit nav ko iestatīt.';

  @override
  String get extFormSwitchOn =>
      'Ieslēdziet paplašinājumu, lai redzētu visus iestatījumus.';

  @override
  String get extFormNotRunning => 'Paplašinājums pašlaik nedarbojas';

  @override
  String get extFormReading => 'Tiek nolasīti iestatījumi…';

  @override
  String extFormMissing(String reason) {
    return 'Var trūkt daļas iestatījumu: $reason';
  }

  @override
  String get extFormDiscardTitle => 'Vai atmest izmaiņas?';

  @override
  String get extFormDiscard => 'Atmest';

  @override
  String get extFormKeepEditing => 'Turpināt rediģēt';

  @override
  String get extFormNotSaved =>
      'Neizdevās saglabāt. Jūsu izmaiņas joprojām ir šeit. Mēģiniet vēlreiz.';

  @override
  String get extFormNoRoom =>
      'Neizdevās saglabāt: šajā ierīcē vairs nav vietas. Jūsu izmaiņas joprojām ir šeit. Atbrīvojiet vietu un saglabājiet vēlreiz.';

  @override
  String get extFormSaved => 'Iestatījumi saglabāti';

  @override
  String extFormProvidersOff(int off, int all) {
    String _temp0 = intl.Intl.pluralLogic(
      off,
      locale: localeName,
      other: 'Izslēgtie sniedzēji: $off no $all',
      one: 'Izslēgtie sniedzēji: $off no $all',
      zero: 'Izslēgtie sniedzēji: $off no $all',
    );
    return '$_temp0';
  }

  @override
  String extSwapUnknown(String version, String repoName) {
    return 'Pašreizējās kopijas vietā tiks instalēta versija $version no repozitorija $repoName, un turpmāk atjauninājumi būs tikai no repozitorija $repoName.';
  }

  @override
  String extSwapKeeps(String repoName) {
    return 'Jūsu šī paplašinājuma iestatījumi, arī paroles, paliks pašreizējai kopijai un būs atkal pieejami, ja pie tās atgriezīsieties. Jaunā kopija sāks no nulles. Instalējiet to tikai tad, ja uzticaties repozitorijam $repoName.';
  }

  @override
  String playerGoOnFrom(String time) {
    return 'Turpināt no $time';
  }

  @override
  String playerGoOnFromOtherDevice(String time) {
    return 'Turpināt no $time, kur skatīšanās apstājās citā ierīcē';
  }

  @override
  String extInstallFrom(String name) {
    return 'Instalēt no repozitorija $name';
  }

  @override
  String get extDetailUpdatesFrom => 'Atjauninājumi no';

  @override
  String get extDetailAlsoIn => 'Pieejams arī';

  @override
  String extDetailVersionNewer(String version, String newer) {
    return '$version (pieejama $newer)';
  }

  @override
  String get extDetailAuthors => 'Autori';

  @override
  String get extDetailLanguages => 'Valodas';

  @override
  String get extDetailTypes => 'Veidi';

  @override
  String get extDetailSize => 'Izmērs';

  @override
  String get extDetailPackage => 'Pakotnes ID';

  @override
  String get extDetailUnlisted =>
      'Turpina darboties, taču atjauninājumus vairs nesaņem';

  @override
  String extDetailUndo(String name) {
    return 'Lai to atsauktu, instalējiet vēlreiz no repozitorija $name';
  }

  @override
  String extRemoveBody(String name) {
    return 'Paplašinājuma $name grāmatzīmes paliks. Paplašinājuma iestatījumi, arī paroles, paliks šajā ierīcē, līdz tos izdzēsīsiet.';
  }

  @override
  String get extForget => 'Dzēst paplašinājuma iestatījumus';

  @override
  String extForgetTitle(String name) {
    return 'Vai dzēst paplašinājuma $name iestatījumus?';
  }

  @override
  String get extForgetBody =>
      'Tiks dzēsts viss, ko šis paplašinājums glabā šajā ierīcē, arī paroles. Ja to instalēsiet vēlreiz, tas sāks no nulles.';

  @override
  String extForgotten(String name) {
    return 'Dzēsti paplašinājuma $name iestatījumi';
  }

  @override
  String extToastInstalled(String name) {
    return 'Instalēts: $name';
  }

  @override
  String extToastUpdated(String name) {
    return 'Atjaunināts: $name';
  }

  @override
  String extToastInstallFailed(String name) {
    return 'Neizdevās instalēt: $name';
  }

  @override
  String extToastUpdateFailed(String name) {
    return 'Neizdevās atjaunināt: $name';
  }

  @override
  String extToastRemoveFailed(String name) {
    return 'Neizdevās noņemt: $name';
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
          'Tiks noņemts repozitorijs un $countString no tā instalēti pakalpojumu sniedzēji.',
      one:
          'Tiks noņemts repozitorijs un $countString no tā instalēts pakalpojumu sniedzējs.',
      zero:
          'Tiks noņemts repozitorijs un $countString no tā instalēti pakalpojumu sniedzēji.',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveRepoOnly => 'Repozitorijs tiks noņemts.';

  @override
  String get extRemoveRepoNothing => 'No tā nekas nav instalēts.';

  @override
  String extRemoveRepoMoves(int count, String name) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$countString pakalpojumu sniedzēji paliks un saņems atjauninājumus no repozitorija $name.',
      one:
          '$countString pakalpojumu sniedzējs paliks un saņems atjauninājumus no repozitorija $name.',
      zero:
          '$countString pakalpojumu sniedzēji paliks un saņems atjauninājumus no repozitorija $name.',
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
          '$countString pakalpojumu sniedzēji paliks, taču atjauninājumus vairs nesaņems.',
      one:
          '$countString pakalpojumu sniedzējs paliks, taču atjauninājumus vairs nesaņems.',
      zero:
          '$countString pakalpojumu sniedzēji paliks, taču atjauninājumus vairs nesaņems.',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveRepoSettings =>
      'Noņemto paplašinājumu iestatījumi, arī paroles, paliks šajā ierīcē.';

  @override
  String extRemoveRepoUnfollows(String name) {
    return 'Sekošana kolekcijai $name tiks pārtraukta.';
  }

  @override
  String get extRemoveRepoChanged => 'Pa šo laiku kaut kas ir mainījies.';

  @override
  String extSwapRemoved(String version, String repoName) {
    return 'Tiks instalēta versija $version no repozitorija $repoName, un turpmāk atjauninājumi būs tikai no repozitorija $repoName.';
  }

  @override
  String extSwapLeft(String repoName) {
    return 'Tas, ko noņemtā kopija atstāja šajā ierīcē, arī paroles, paliks tikai tai, un jaunā kopija to nevar nolasīt. Instalējiet to tikai tad, ja uzticaties repozitorijam $repoName.';
  }

  @override
  String get debrid => 'Debrid';

  @override
  String get debridAbout =>
      'Torrenti tiek atskaņoti caur jūsu debrid pakalpojumu kā tiešās saites.';

  @override
  String get debridNotPremium => 'Nav premium konts';

  @override
  String debridCodeRefused(String service) {
    return '$service vairs nepieņem šo kodu';
  }

  @override
  String get debridCodeUnread => 'Saglabāto kodu pašlaik nevar nolasīt';

  @override
  String get debridStoreUnread => 'Aizsargāto krātuvi pašlaik nevar nolasīt';

  @override
  String get debridService => 'Pakalpojums';

  @override
  String get debridCode => 'Kods';

  @override
  String get debridShowCode => 'Rādīt kodu';

  @override
  String debridCodeFrom(String page) {
    return 'Nokopējiet to šeit: $page.';
  }

  @override
  String debridCodeNeeded(String service) {
    return 'Ievadiet savu $service kodu.';
  }

  @override
  String debridCodeNeededUnread(String service) {
    return 'Ievadiet savu $service kodu. Saglabāto kodu pašlaik nevar nolasīt.';
  }

  @override
  String get debridCodeSaved => 'Kods ir saglabāts.';

  @override
  String get debridReplace => 'Aizstāt';

  @override
  String debridCodeWrong(String service) {
    return '$service ziņo, ka šis kods ir nepareizs. Vēlreiz nokopējiet to no sava konta lapas.';
  }

  @override
  String debridNoAnswer(String service) {
    return '$service laikus neatbildēja.';
  }

  @override
  String get debridOffline => 'Šķiet, jūs esat bezsaistē.';

  @override
  String debridTrouble(String service) {
    return 'Pakalpojumam $service pašlaik ir problēmas.';
  }

  @override
  String debridTooMany(String service) {
    return '$service saņēma pārāk daudz pieprasījumu. Uzgaidiet minūti.';
  }

  @override
  String debridBlocked(String service) {
    return '$service noraida šo tīklu. Iemesls var būt VPN vai jūsu interneta pakalpojumu sniedzējs.';
  }

  @override
  String debridLocked(String service) {
    return 'Pakalpojumā $service šis konts ir bloķēts.';
  }

  @override
  String debridSays(String service, String message) {
    return '$service ziņo: $message';
  }

  @override
  String debridAnswerUnread(String service) {
    return '$service sniedza atbildi, ko SkyStream nevar nolasīt. Vēlāk mēģiniet vēlreiz.';
  }

  @override
  String get debridNotSaved => 'Neizdevās saglabāt kodu. Vai disks ir pilns?';

  @override
  String get debridNotDeleted => 'Neizdevās dzēst kodu. Vai disks ir pilns?';

  @override
  String get debridCodeUnreadNote =>
      'Saglabāto kodu pašlaik nevar nolasīt. Kamēr tā ir, debrid ir izslēgts.';

  @override
  String get debridStoreUnreadNote =>
      'Aizsargāto krātuvi pašlaik nevar nolasīt. Kamēr tā ir, tajā saglabātais kods nedarbojas.';

  @override
  String get debridDisconnectBody =>
      'Saglabātais kods tiks dzēsts. Lai kontu saistītu no jauna, kods būs jāievada vēlreiz.';

  @override
  String get libraryReasonDebridSignIn => 'Pierakstieties debrid pakalpojumā';

  @override
  String get libraryReasonDebridAccount =>
      'Debrid konts pašlaik vairāk nepieņem';

  @override
  String get libraryReasonDebridFetch => 'Debrid pakalpojums nevarēja to iegūt';

  @override
  String get libraryDebridFetches => 'Debrid pakalpojums to iegūst';

  @override
  String get libraryNoticeOpen => 'Atveriet SkyStream, lai turpinātu.';

  @override
  String libraryNoticeCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString lejupielādes',
      one: '$countString lejupielāde',
      zero: '$countString lejupielāžu',
    );
    return '$_temp0';
  }

  @override
  String libraryNoticeFinishedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count lejupielādes pabeigtas',
      one: '$count lejupielāde pabeigta',
      zero: '$count lejupielādes pabeigtas',
    );
    return '$_temp0';
  }

  @override
  String libraryNoticeStoppedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count lejupielādes apstājās',
      one: '$count lejupielāde apstājās',
      zero: '$count lejupielādes apstājās',
    );
    return '$_temp0';
  }

  @override
  String get libraryNoticeNoMemory =>
      'Tiek gaidīts, līdz ierīcē būs vairāk brīvas operatīvās atmiņas';

  @override
  String extInstallAll(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Instalēt visus ($countString)';
  }

  @override
  String get extAllInstalled => 'Viss ir instalēts';

  @override
  String get extStop => 'Apturēt';

  @override
  String extInstallingOf(int at, int total) {
    final intl.NumberFormat atNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String atString = atNumberFormat.format(at);
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return 'Instalēšana: $atString no $totalString…';
  }

  @override
  String extCountFailed(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'neizdevās: $countString';
  }

  @override
  String get extInstallStopped => 'Apturēts';

  @override
  String extCountElsewhere(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'no cita repozitorija: $countString',
      one: 'no cita repozitorija: $countString',
      zero: 'no cita repozitorija: $countString',
    );
    return '$_temp0';
  }

  @override
  String extInstalledFrom(String name) {
    return 'Instalēts no repozitorija $name';
  }

  @override
  String get extStopFollowing => 'Pārtraukt sekošanu';

  @override
  String extStopFollowingAsk(String name) {
    return 'Vai pārtraukt sekošanu kolekcijai $name?';
  }

  @override
  String get extStopFollowingBody =>
      'Kolekcijas pievienotie repozitoriji ar to paplašinājumiem paliks. Jauni kolekcijas repozitoriji vairs netiks pievienoti.';

  @override
  String get extCollectionBrought => 'Pievienotie repozitoriji';

  @override
  String extCollectionMissing(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Sarakstā ir vēl $count repozitoriji, kuru šeit nav.',
      one: 'Sarakstā ir vēl $count repozitorijs, kura šeit nav.',
      zero: 'Sarakstā ir vēl $count repozitoriji, kuru šeit nav.',
    );
    return '$_temp0';
  }

  @override
  String get extCollectionBroughtNone =>
      'Šeit nav neviena šīs kolekcijas repozitorija.';

  @override
  String get extAddHelp => 'Ielīmējiet adresi vai ievadiet kodu.';

  @override
  String get extAddField => 'Repozitorija adrese vai kods';

  @override
  String get extAddPaste => 'Ielīmēt';

  @override
  String get extAddNothingToPaste => 'Nav teksta, ko ielīmēt';

  @override
  String get extAddAdd => 'Pievienot';

  @override
  String get extAddAdding => 'Pievienošana…';

  @override
  String extAddReading(int done, int total) {
    return 'Repozitorijs $done/$total…';
  }

  @override
  String extAddOpenPage(String page) {
    return 'Atvērt “$page”';
  }

  @override
  String extAddAdded(String name, String what) {
    return 'Pievienots: $name · $what';
  }

  @override
  String extAddAddedNamed(String name) {
    return 'Pievienots: $name';
  }

  @override
  String extAddFollowed(int count, String name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Pievienoti $count repozitoriji no kolekcijas $name',
      one: 'Pievienots $count repozitorijs no kolekcijas $name',
      zero: 'Pievienoti $count repozitoriji no kolekcijas $name',
    );
    return '$_temp0';
  }

  @override
  String extAddFollowedSome(int count, int total, String name) {
    return 'No kolekcijas $name pievienotie repozitoriji: $count no $total';
  }

  @override
  String extAddAlready(String name) {
    return 'Jau pievienots · $name';
  }

  @override
  String get extSettingsNeedsAttention => 'Iestatījumi, nepieciešama rīcība';

  @override
  String extNewsUpdatedOne(String name) {
    return 'Atjaunināts: $name';
  }

  @override
  String extNewsUpdatedTwo(String first, String second) {
    return 'Atjaunināti: $first un $second';
  }

  @override
  String extNewsUpdated(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sniedzēji atjaunināti',
      one: '$count sniedzējs atjaunināts',
      zero: '$count sniedzēji atjaunināti',
    );
    return '$_temp0';
  }

  @override
  String extNewsFreshOne(String name) {
    return 'Jauns sniedzējs: $name';
  }

  @override
  String extNewsFreshTwo(String first, String second) {
    return 'Jauni sniedzēji: $first un $second';
  }

  @override
  String extNewsFresh(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count jauni sniedzēji',
      one: '$count jauns sniedzējs',
      zero: '$count jaunu sniedzēju',
    );
    return '$_temp0';
  }

  @override
  String extNewsUpdatedExtensions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count paplašinājumi atjaunināti',
      one: '$count paplašinājums atjaunināts',
      zero: '$count paplašinājumi atjaunināti',
    );
    return '$_temp0';
  }

  @override
  String extNewsFreshOneExtension(String name) {
    return 'Jauns paplašinājums: $name';
  }

  @override
  String extNewsFreshTwoExtensions(String first, String second) {
    return 'Jauni paplašinājumi: $first un $second';
  }

  @override
  String extNewsFreshExtensions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count jauni paplašinājumi',
      one: '$count jauns paplašinājums',
      zero: '$count jaunu paplašinājumu',
    );
    return '$_temp0';
  }

  @override
  String extSwapMayKeep(String repoName) {
    return 'Nav zināms, kuram repozitorijam paredzēti paplašinājuma iestatījumi, tāpēc jaunā kopija, iespējams, varēs tos nolasīt, arī paroles. Instalējiet to tikai tad, ja uzticaties repozitorijam $repoName.';
  }

  @override
  String extSwapGets(String repoName) {
    return 'Jūsu šī paplašinājuma iestatījumi, arī paroles, bija paredzēti kopijai no repozitorija $repoName, tāpēc jaunā kopija tos saņems. Instalējiet to tikai tad, ja uzticaties repozitorijam $repoName.';
  }

  @override
  String extSwapKeepsFor(String source, String repoName) {
    return 'Jūsu šī paplašinājuma iestatījumi, arī paroles, tiek glabāti kopijai no repozitorija $source. Jaunā kopija tos nevar nolasīt. Instalējiet to tikai tad, ja uzticaties repozitorijam $repoName.';
  }

  @override
  String extSwapGoesBack(String repoName) {
    return 'Jūsu šī paplašinājuma iestatījumi, arī paroles, paliks pašreizējai kopijai. Jaunā kopija atgūs iestatījumus no laika, kad paplašinājums bija no repozitorija $repoName. Instalējiet to tikai tad, ja uzticaties repozitorijam $repoName.';
  }

  @override
  String extKeptFrom(String source) {
    return 'Repozitorijam $source paredzētie paplašinājuma iestatījumi ir saglabāti. Šī kopija tos nevar nolasīt.';
  }

  @override
  String get extKeptOld =>
      'Paplašinājuma agrākie iestatījumi ir saglabāti, taču nav zināms, kuram repozitorijam tie paredzēti. Šī kopija tos nevar nolasīt.';

  @override
  String get extKeptUse => 'Izmantot tos šeit';

  @override
  String extKeptUseFrom(String source) {
    return 'Izmantot iestatījumus: $source';
  }

  @override
  String get extKeptUseOld => 'Izmantot agrākos iestatījumus';

  @override
  String extKeptTitle(String name) {
    return 'Vai šeit izmantot šos paplašinājuma $name iestatījumus?';
  }

  @override
  String extKeptBody(String name, String source, String repoName) {
    return 'Ja izmantosiet repozitorijam $source paredzētos iestatījumus, šī paplašinājuma $name kopija varēs tos nolasīt, arī paroles, bet šajā kopijā iestatītais tiks dzēsts. Dariet to tikai tad, ja uzticaties repozitorijam $repoName.';
  }

  @override
  String extKeptBodyOld(String name, String repoName) {
    return 'Nav zināms, kuram repozitorijam šie iestatījumi paredzēti. Ja tos izmantosiet, šī paplašinājuma $name kopija varēs tos nolasīt, arī paroles, bet šajā kopijā iestatītais tiks dzēsts. Dariet to tikai tad, ja uzticaties repozitorijam $repoName.';
  }

  @override
  String extKeptUsed(String name) {
    return '$name tagad tos izmanto';
  }

  @override
  String get titleChannelDetails => 'Informācija par kanālu';

  @override
  String playerQualityLowered(String quality, String better) {
    return 'Tagad: $quality. Kvalitāte $better šai ierīcei ir pārāk prasīga.';
  }

  @override
  String get titleDownloadByDebrid => 'To iegūs jūsu debrid pakalpojums';

  @override
  String get titleDownloadAllByDebrid =>
      'Šīs sērijas iegūs jūsu debrid pakalpojums';

  @override
  String titleDebridRefused(String service) {
    return '$service noraida kodu';
  }

  @override
  String titleDebridRefusedWay(
    String settings,
    String accounts,
    String debrid,
  ) {
    return 'Ievadiet to vēlreiz: $settings › $accounts › $debrid.';
  }

  @override
  String extRowMoved(String name) {
    return 'Atjauninājumi tagad no: $name';
  }

  @override
  String get extAboutProvider => 'Par šo pakalpojumu sniedzēju';

  @override
  String extHubPaused(String system) {
    return '$system: izslēgts · atjaunināšana pauzēta';
  }

  @override
  String get extNuvioSwitch => 'Nuvio skrāperi';

  @override
  String get extNuvioOn =>
      'Filmu un seriālu avotu meklēšana līdztekus citiem paplašinājumiem.';

  @override
  String get extNuvioOff =>
      'Izslēgts: skrāperos avoti netiek meklēti. Nekas netiek noņemts.';

  @override
  String get extLeftForgetOne => 'Dzēst šos iestatījumus';

  @override
  String get extLeftForget => 'Dzēst šos iestatījumus';

  @override
  String extLeftBehind(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Palikuši $countString sniedzēju iestatījumi',
      one: 'Palikuši $countString sniedzēja iestatījumi',
      zero: 'Palikuši $countString sniedzēju iestatījumi',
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
      other: 'palikuši iestatījumi: $countString',
      one: 'palikuši iestatījumi: $countString',
      zero: 'palikuši iestatījumi: $countString',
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
      other: 'Vai dzēst $countString pakalpojumu sniedzēju iestatījumus?',
      one: 'Vai dzēst $countString pakalpojumu sniedzēja iestatījumus?',
      zero: 'Vai dzēst $countString pakalpojumu sniedzēju iestatījumus?',
    );
    return '$_temp0';
  }

  @override
  String get extLeftBody => 'Tiks dzēstas arī paroles. To nevar atsaukt.';

  @override
  String extLeftForgotten(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Dzēsti $countString sniedzēju iestatījumi',
      one: 'Dzēsti $countString sniedzēja iestatījumi',
      zero: 'Dzēsti $countString sniedzēju iestatījumi',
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
      other: 'Neizdevās dzēst $countString sniedzēju iestatījumus',
      one: 'Neizdevās dzēst $countString sniedzēja iestatījumus',
      zero: 'Neizdevās dzēst $countString sniedzēju iestatījumus',
    );
    return '$_temp0';
  }

  @override
  String get extLeftNone => 'Vairs nav iestatījumu, ko dzēst';

  @override
  String extHubUpdatingExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Tiek atjaunināti $countString paplašinājumi…',
      one: 'Tiek atjaunināts $countString paplašinājums…',
      zero: 'Tiek atjaunināti $countString paplašinājumi…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineExtensions => 'Bezsaistē · paplašinājumi darbojas';

  @override
  String get extHubAutomaticExtensions => 'Automātiska atjaunināšana';

  @override
  String extCountExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString paplašinājumi',
      one: '$countString paplašinājums',
      zero: '$countString paplašinājumu',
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
      other: 'Meklēt paplašinājumus ($countString)',
      one: 'Meklēt paplašinājumus ($countString)',
      zero: 'Meklēt paplašinājumus ($countString)',
    );
    return '$_temp0';
  }

  @override
  String extNoMatchExtensions(String query) {
    return 'Vaicājumam “$query” neatbilst neviens paplašinājums';
  }

  @override
  String get extNothingInstalledExtensions =>
      'Vēl nekas nav instalēts. Atveriet kādu no tālāk redzamajiem repozitorijiem, lai instalētu paplašinājumus.';

  @override
  String get extFirstRunExtensionsTitle =>
      'Pievienojiet repozitoriju, lai iegūtu paplašinājumus';

  @override
  String get extFirstRunExtensionsBody =>
      'Repozitoriju sarakstos ir paplašinājumi, kurus varat instalēt. Ielīmējiet adresi vai ievadiet kodu.';

  @override
  String extRemoveRepoGoesExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Tiks noņemts repozitorijs un $countString no tā instalēti paplašinājumi.',
      one:
          'Tiks noņemts repozitorijs un $countString no tā instalēts paplašinājums.',
      zero:
          'Tiks noņemts repozitorijs un $countString no tā instalēti paplašinājumi.',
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
          '$countString paplašinājumi paliks, taču atjauninājumus vairs nesaņems.',
      one:
          '$countString paplašinājums paliks, taču atjauninājumus vairs nesaņems.',
      zero:
          '$countString paplašinājumi paliks, taču atjauninājumus vairs nesaņems.',
    );
    return '$_temp0';
  }

  @override
  String get extAboutExtension => 'Par šo paplašinājumu';

  @override
  String get extAboutScraper => 'Par šo skrāperi';

  @override
  String extRemoveBodyBookmarks(String name) {
    return 'Paplašinājuma $name grāmatzīmes paliks.';
  }

  @override
  String get extAddHelpLink =>
      'Ielīmējiet adresi vai cloudstreamrepo:// saiti vai arī ievadiet kodu.';

  @override
  String get extAddsRepositories => 'Repozitoriju pievienošana';

  @override
  String extNamesAndMore(String names, int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$names un vēl $countString';
  }

  @override
  String extRowNewerPaused(String version, String system) {
    return 'Versija $version ir gatava. Tā tiks instalēta, kad būs ieslēgts $system atbalsts.';
  }

  @override
  String extAddedBy(String name) {
    return 'Pievienots ar paplašinājumu $name';
  }

  @override
  String extOpenSite(String host) {
    return 'Atvērt $host';
  }

  @override
  String extSupportCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Atbalsts ($countString)';
  }

  @override
  String get extWindowOpening => 'Tiek atvērti iestatījumi…';

  @override
  String get extWindowOpeningMessages => 'Tiek atvērti ziņojumi…';

  @override
  String get extWindowNone => 'Iestatījumu loga vairs nav';

  @override
  String get extWindowNoMessages => 'Ziņojumu vairs nav';

  @override
  String get extWindowNotOpened => 'Paplašinājuma logu neizdevās atvērt';

  @override
  String get extWindowApplying => 'Tiek piemēroti iestatījumi…';

  @override
  String get extWindowApplied => 'Iestatījumi piemēroti';

  @override
  String get extWindowNotApplied => 'Saglabāts, taču tagad neizdodas ielādēt';

  @override
  String get extWindowStopped => 'Paplašinājuma logs pārstāja darboties';

  @override
  String extWhy(String what, String why) {
    return '$what: $why';
  }

  @override
  String get libraryOnlyOneHere =>
      'Šai ierīcei ir maz operatīvās atmiņas, tāpēc vērtība vienmēr ir 1';

  @override
  String get extFormPassword => 'Parole ir saglabāta';

  @override
  String get extFormPasswordShut =>
      'Parole ir saglabāta, taču pašlaik to nevar nolasīt';

  @override
  String get extFormPasswordLost => 'Saglabāto paroli vairs nevar nolasīt';

  @override
  String get extFormPasswordReplace => 'Aizstāt';

  @override
  String get extFormPasswordRemove => 'Noņemt';

  @override
  String get extFormPasswordGoes => 'Tiks noņemta, kad saglabāsiet';

  @override
  String get extFormPasswordEmpty =>
      'Atstājiet lauku tukšu, lai paturētu saglabāto paroli.';

  @override
  String get extFormNoNumber => 'Tas nav skaitlis';

  @override
  String get extFormNotChosen => 'Nav izvēlēts';

  @override
  String get extFormDefaults => 'Izmantot noklusējumus';

  @override
  String get extFormShut =>
      'Saglabāto paroli pašlaik nevar nolasīt, jo šīs ierīces aizsargātā krātuve neatbild. Kamēr tā ir, šis skrāperis nedarbojas.';

  @override
  String get extFormLost =>
      'Dažus saglabātos iestatījumus šajā ierīcē vairs nevar nolasīt. Skrāperis nedarbosies, līdz tos ievadīsiet vēlreiz un saglabāsiet.';

  @override
  String get extFormKeyShut =>
      'Neizdevās saglabāt: šīs ierīces aizsargātā krātuve neatbild. Jūsu izmaiņas joprojām ir šeit. Mēģiniet vēlreiz vai izvēlieties “Tik un tā saglabāt”: tad būs no jauna jāievada visas pārējās skrāperiem saglabātās paroles.';

  @override
  String get extFormUnread =>
      'Saglabātos iestatījumus pašlaik nevar nolasīt. Tie netiek dzēsti.';

  @override
  String extFormNoFields(String reason) {
    return '$reason. Saglabātie iestatījumi netiek dzēsti.';
  }

  @override
  String extCountScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString skrāperi',
      one: '$countString skrāperis',
      zero: '$countString skrāperu',
    );
    return '$_temp0';
  }

  @override
  String extCountOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'ieslēgti: $countString';
  }

  @override
  String extCountGone(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'noņemti: $countString';
  }

  @override
  String get extNotCheckedNow => 'nav pārbaudīts';

  @override
  String extSearchHintScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Meklēt skrāperus ($countString)',
      one: 'Meklēt skrāperus ($countString)',
      zero: 'Meklēt skrāperus ($countString)',
    );
    return '$_temp0';
  }

  @override
  String extNoMatchScrapers(String query) {
    return 'Vaicājumam “$query” neatbilst neviens skrāperis';
  }

  @override
  String get extNothingOn =>
      'Nav ieslēgts neviens skrāperis. Atveriet kādu no tālāk redzamajiem repozitorijiem, lai ieslēgtu skrāperus.';

  @override
  String get extFirstRunScrapersTitle =>
      'Pievienojiet repozitoriju, lai iegūtu skrāperus';

  @override
  String get extFirstRunScrapersBody =>
      'Repozitoriju sarakstos ir skrāperi, kurus varat ieslēgt. Ielīmējiet repozitorija adresi.';

  @override
  String extHubUpdatingScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Tiek atjaunināti $countString skrāperi…',
      one: 'Tiek atjaunināts $countString skrāperis…',
      zero: 'Tiek atjaunināti $countString skrāperi…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineScrapers => 'Bezsaistē · skrāperi nemainīti';

  @override
  String get extHubAutomaticScrapers => 'Automātiska atjaunināšana';

  @override
  String get extTest => 'Testēt';

  @override
  String get extTesting => 'Notiek testēšana…';

  @override
  String extTestSources(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString avoti',
      one: '$countString avots',
      zero: '$countString avotu',
    );
    return '$_temp0';
  }

  @override
  String extTestHeight(String height) {
    return 'līdz ${height}p';
  }

  @override
  String get extTestNone => 'Testa nosaukumam avotu nav';

  @override
  String get extTestNoneWhy =>
      'Mazas vai reģionālas vietnes skrāperim šī nosaukuma var vienkārši nebūt';

  @override
  String get extTestFailed => 'Tests neizdevās';

  @override
  String extTestFailedWhy(String reason) {
    return 'Tests neizdevās: $reason';
  }

  @override
  String get extPasswordMissing => 'Trūkst paroles';

  @override
  String get extPasswordMissingWhy =>
      'Šī ierīce nevar nolasīt saglabāto paroli. Ievadiet to vēlreiz skrāpera iestatījumos.';

  @override
  String extLeftOut(String name) {
    return 'Nevar darboties līdztekus skrāperim $name';
  }

  @override
  String get extLeftOutWhy =>
      'Ieslēgts var būt tikai viens no abiem. Lai izmantotu šo, otrs jāizslēdz';

  @override
  String get extBadgeOffByDefault => 'Sākumā izslēgts';

  @override
  String get extBadgeLimited => 'Ierobežots';

  @override
  String get extBadgeNotHere => 'Nav šai ierīcei';

  @override
  String get extMarkOffByDefault =>
      'Autors to atstāj izslēgtu, līdz jūs to ieslēdzat';

  @override
  String get extMarkLimited => 'Autors norāda, ka tas atrod maz avotu';

  @override
  String get extMarkNotHere =>
      'Autors to veidojis cita veida ierīcēm, tāpēc šeit to nevar ieslēgt';

  @override
  String get extDetailFormats => 'Formāti';

  @override
  String get extTurnAllOn => 'Ieslēgt visus';

  @override
  String get extTurnAllOff => 'Izslēgt visus';

  @override
  String extTurnedOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Ieslēgti $countString skrāperi',
      one: 'Ieslēgts $countString skrāperis',
      zero: 'Nupat ieslēgti skrāperi: $countString',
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
      other: 'Izslēgti $countString skrāperi',
      one: 'Izslēgts $countString skrāperis',
      zero: 'Nupat izslēgti skrāperi: $countString',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveScrapers =>
      'Šī repozitorija skrāperi tiks noņemti no ierīces kopā ar to iestatījumiem un parolēm. Iestatījumi, ko izmanto arī cita repozitorija skrāperis, paliks.';

  @override
  String extRemoveScrapersOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Noņemamajā repozitorijā ieslēgtie skrāperi: $countString.',
      one: 'Noņemamajā repozitorijā ieslēgtie skrāperi: $countString.',
      zero: 'Noņemamajā repozitorijā ieslēgtie skrāperi: $countString.',
    );
    return '$_temp0';
  }

  @override
  String get extAddHelpAddress =>
      'Ielīmējiet Nuvio repozitorija manifesta adresi.';

  @override
  String get extAddFieldAddress => 'Repozitorija adrese';

  @override
  String get libraryFolderLost =>
      'Tiks saglabāts lietotnes SkyStream failos. Jūsu agrāko lejupielāžu mapi lietotne vairs nevar izmantot.';

  @override
  String migrationPartFailed(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'Neizdevās pārnest iestatījumus.',
      'secrets': 'Neizdevās pārnest pierakstīšanās datus.',
      'history': 'Neizdevās pārnest skatīšanās vēsturi.',
      'library': 'Neizdevās pārnest grāmatzīmes.',
      'downloads': 'Neizdevās pārnest lejupielādes.',
      'extensionData': 'Neizdevās pārnest paplašinājumu saglabātos datus.',
      'extensions': 'Neizdevās pārnest paplašinājumus.',
      'other': 'Neizdevās pārnest daļu bibliotēkas.',
    });
    return '$_temp0';
  }

  @override
  String get migrationPartHint =>
      'Mēģiniet vēlreiz vai izlaidiet šo daļu. Tā paliks šajā ierīcē.';

  @override
  String migrationStoppedAt(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'Process apstājās pie iestatījumiem.',
      'secrets': 'Process apstājās pie pierakstīšanās datiem.',
      'history': 'Process apstājās pie skatīšanās vēstures.',
      'library': 'Process apstājās pie grāmatzīmēm.',
      'downloads': 'Process apstājās pie lejupielādēm.',
      'extensionData':
          'Process apstājās pie paplašinājumu saglabātajiem datiem.',
      'extensions': 'Process apstājās pie paplašinājumiem.',
      'other': 'Process apstājās pie kādas bibliotēkas daļas.',
    });
    return '$_temp0 Mēģiniet vēlreiz vai izlaidiet šo daļu. Tā paliks šajā ierīcē.';
  }

  @override
  String get migrationStoppedAgain =>
      'Mēģiniet vēlreiz vai izlaidiet pārējo. Tas paliks šajā ierīcē.';

  @override
  String get migrationNoRoom => 'Šajā ierīcē vairs nav vietas.';

  @override
  String get migrationNoRoomHint =>
      'Atbrīvojiet vietu un mēģiniet vēlreiz. Vai arī atveriet SkyStream tagad: nākamajā palaišanas reizē notiks vēl viens mēģinājums.';

  @override
  String get migrationNoRoomOnly => 'Atbrīvojiet vietu un mēģiniet vēlreiz.';

  @override
  String get migrationNotRead => 'Bibliotēkas atjaunināšana netika pabeigta.';

  @override
  String get migrationNotReadHint =>
      'Mēģiniet vēlreiz. Vai arī atveriet SkyStream tagad: nākamajā palaišanas reizē notiks vēl viens mēģinājums.';

  @override
  String get migrationTryAgain => 'Mēģināt vēlreiz';

  @override
  String get migrationContinue => 'Izlaist šo daļu';

  @override
  String get migrationContinueRest => 'Izlaist pārējo';

  @override
  String get migrationNotNow => 'Ne tagad';

  @override
  String get importNewsTitle => 'Daļu datu no vecās versijas neizdevās pārnest';

  @override
  String importNewsPart(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'Iestatījumi',
      'secrets': 'Pierakstīšanās dati',
      'history': 'Skatīšanās vēsture',
      'library': 'Grāmatzīmes',
      'downloads': 'Lejupielādes',
      'extensionData': 'Paplašinājumu saglabātie dati',
      'extensions': 'Paplašinājumi',
      'other': 'Daļa bibliotēkas',
    });
    return '$_temp0';
  }

  @override
  String importNewsStays(String settings, String app) {
    return 'Vecās versijas dati joprojām ir šajā ierīcē. Mēģiniet vēlreiz tagad vai vēlāk: $settings › $app.';
  }

  @override
  String importNewsExtensions(int count, String settings) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Vēlreiz jāinstalē $count paplašinājumi',
      one: 'Vēlreiz jāinstalē $count paplašinājums',
      zero: 'Vēlreiz jāinstalē $count paplašinājumi',
    );
    return '$_temp0: atveriet $settings.';
  }

  @override
  String importNewsSignIns(String settings, String accounts) {
    return 'Ja iepriekš izmantojāt skatīšanās uzskaites pakalpojumus, pierakstieties tajos vēlreiz: $settings › $accounts.';
  }

  @override
  String get homeNoPageBody =>
      'Jūsu paplašinājumiem nav sākuma ekrāna lapas. Meklējiet saturu sadaļā “Izpētīt” vai “Meklēt”.';

  @override
  String get extAddonsTitle => 'Jūsu papildinājumi';

  @override
  String get extAddonsOrder =>
      'Meklēšana notiek šādā secībā. Informāciju par nosaukumu sniedz pirmais papildinājums, kuram tā ir.';

  @override
  String get extAddonsNone =>
      'Vēl nav papildinājumu. Pievienojiet kādu pēc adreses vai izvēlieties tālāk.';

  @override
  String get extAddonLink => 'Papildinājuma saite';

  @override
  String get extAddonHelp =>
      'Ielīmējiet papildinājuma adresi vai tā stremio:// saiti. Kad papildinājums tā vietnē ir iestatīts, nokopējiet pogas “Install” saiti.';

  @override
  String get extAddonCatalogs => 'Katalogi';

  @override
  String extAddonAnswered(String when) {
    return 'Pēdējā atbilde: $when';
  }

  @override
  String extAddonNoAnswer(String when, String reason) {
    return 'Nav atbildes ($when): $reason';
  }

  @override
  String get extAddonNeedsSetup => 'Nav iestatīts';

  @override
  String get extAddonOffHelps =>
      'Izslēgts. Joprojām nodrošina informāciju un meklēšanu citiem papildinājumiem.';

  @override
  String get extAddonSetUp => 'Iestatīt';

  @override
  String extAddonSetUpNamed(String name) {
    return 'Iestatīt: $name';
  }

  @override
  String extAddonSetUpElsewhere(String host) {
    return 'Iestatiet to tālrunī vai datorā vietnē $host un pēc tam pievienojiet tur iegūto saiti.';
  }

  @override
  String get extAddonConfigure => 'Konfigurēt pārlūkā';

  @override
  String get extAddonAgain => 'Pievienot vēlreiz';

  @override
  String extAddonAgainNamed(String name) {
    return 'Pievienot vēlreiz: $name';
  }

  @override
  String extAddonPriority(int place, int count) {
    return 'Prioritāte: $place no $count';
  }

  @override
  String get extAddonMoveUp => 'Pārvietot augšup';

  @override
  String get extAddonMoveDown => 'Pārvietot lejup';

  @override
  String get extAddonCheck => 'Pārbaudīt šo papildinājumu';

  @override
  String get extAddonHelps => 'Palīdzēt citiem papildinājumiem';

  @override
  String get extAddonHelpsLine =>
      'Nodrošina informāciju un meklēšanu, ja citiem papildinājumiem to nav. Bez tā daļu satura nevarēs atvērt.';

  @override
  String get extAddonRemoveBody =>
      'Tā katalogi un avoti tiks noņemti. No tā pievienotās grāmatzīmes paliks un būs atveramas, ja saturs ir citā papildinājumā.';

  @override
  String get extAddonRemoveHelps =>
      'Tas joprojām nodrošinās informāciju un meklēšanu citiem papildinājumiem.';

  @override
  String extAddonReplaced(String name) {
    return 'Atjaunināts: $name. Jaunā konfigurācija aizstāja iepriekšējo.';
  }

  @override
  String get extAddonServer => 'Serveris';

  @override
  String get extAddonGives => 'Ko tas sniedz';

  @override
  String get extAddonAbout => 'Par šo papildinājumu';

  @override
  String extAddonSearchHint(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Meklēt papildinājumus ($count)',
      one: 'Meklēt papildinājumus ($count)',
      zero: 'Meklēt papildinājumus ($count)',
    );
    return '$_temp0';
  }

  @override
  String extAddonNoMatch(String query) {
    return 'Vaicājumam “$query” neatbilst neviens papildinājums';
  }

  @override
  String get extAboutCinemeta =>
      'Stremio filmu un seriālu saraksti ar informāciju';

  @override
  String get extAboutOpenSubtitles => 'Subtitri daudzās valodās';

  @override
  String get extDiscoverTitle => 'Atklāt';

  @override
  String extDiscoverFailed(String reason) {
    return 'Neizdevās ielādēt sadaļu “Atklāt”: $reason';
  }

  @override
  String get extDiscoverEmpty => 'Stremio saraksts pašlaik ir tukšs.';

  @override
  String get extDiscoverOffline =>
      'Jūs esat bezsaistē. Mēģiniet vēlreiz, kad būs savienojums.';

  @override
  String get extDiscoverUnread =>
      'Neizdevās nolasīt Stremio sarakstu. Vēlāk mēģiniet vēlreiz.';

  @override
  String extHubCheckingAddons(int done, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: 'Papildinājums $done/$total: notiek pārbaude…',
      one: 'Papildinājums $done/$total: notiek pārbaude…',
      zero: 'Papildinājums $done/$total: notiek pārbaude…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineAddons => 'Bezsaistē · vajadzīgs savienojums';

  @override
  String extHubNotCheckedAddons(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Neizdevās pārbaudīt $count papildinājumus',
      one: 'Neizdevās pārbaudīt $count papildinājumu',
      zero: 'Neizdevās pārbaudīt $count papildinājumus',
    );
    return '$_temp0';
  }

  @override
  String get extHubAutomaticAddons => 'Automātiska atjaunināšana';

  @override
  String get extUpdateWebView => 'Atjaunināt WebView';

  @override
  String get libraryAllDownloads => 'Visas lejupielādes';

  @override
  String extHomeShows(String name) {
    return 'Sākuma ekrānā tagad ir $name';
  }

  @override
  String get extAddonOnExplore => 'Tā katalogi ir sadaļā “Izpētīt”';

  @override
  String get extensionPageAsks => 'Tīmekļa lapa';

  @override
  String get extListInstalled => 'Visi instalētie';

  @override
  String get extReposInUse => 'Tiek izmantoti';

  @override
  String get extReposMore => 'Citi repozitoriji';

  @override
  String extSearchRepositories(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Meklēt repozitorijus ($countString)',
      one: 'Meklēt repozitorijus ($countString)',
      zero: 'Meklēt repozitorijus ($countString)',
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

    return 'Instalēti: $countString no $totalString';
  }

  @override
  String extOnOfTotal(int count, int total) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return 'Ieslēgti: $countString no $totalString';
  }

  @override
  String playerSubtitleKeyRefused(
    String service,
    String settings,
    String accounts,
  ) {
    return '$service nepieņem jūsu atslēgu. Ievadiet to vēlreiz: $settings › $accounts.';
  }

  @override
  String playerSubtitleSignInRefused(
    String service,
    String settings,
    String accounts,
  ) {
    return '$service nepieņem jūsu vārdu vai paroli. Ievadiet tos vēlreiz: $settings › $accounts.';
  }

  @override
  String get extReposFollowed => 'Saraksti, kuriem sekojat';

  @override
  String playerQualityLoweredSlow(String quality, String better) {
    return 'Tagad: $quality. Kvalitātei $better savienojums ir pārāk lēns.';
  }

  @override
  String playerSourceChangedSlow(String source, String before) {
    return 'Tagad: avots $source. Avots $before ielādējās pārāk lēni.';
  }

  @override
  String playerTooSlowOffer(String options, String tab) {
    return 'Šis avots ielādējas pārāk lēni. Citi: $options › $tab';
  }

  @override
  String playOnDevice(String name) {
    return 'Atskaņot ierīcē $name';
  }

  @override
  String playOnSent(String name) {
    return 'Nosūtīts uz ierīci $name';
  }

  @override
  String playOnNotReached(String name) {
    return 'Ierīce $name neatbild. Atveriet tajā SkyStream; abām ierīcēm jābūt vienā Wi-Fi tīklā.';
  }

  @override
  String playOnRefused(String name) {
    return 'Ierīcē $name neizdevās atvērt šo nosaukumu.';
  }

  @override
  String get phoneRemote => 'Tālrunis kā pults';

  @override
  String get phoneRemoteLineHere => 'Vadiet SkyStream šajā ierīcē ar tālruni';

  @override
  String get phoneRemoteLinePhone => 'Vadiet SkyStream savā TV vai datorā';

  @override
  String get remoteAllow => 'Atļaut tālruņiem vadīt SkyStream';

  @override
  String get remoteAllowLine => 'Mājas tīklā, bez interneta';

  @override
  String get remoteStepNetwork => 'Savienojiet tālruni ar to pašu mājas tīklu.';

  @override
  String remoteStepOpen(String settings, String page) {
    return 'Tālrunī atveriet SkyStream un pēc tam $settings › $page.';
  }

  @override
  String remoteStepChoose(String name) {
    return 'Izvēlieties tur ierīci $name un ievadiet šo kodu:';
  }

  @override
  String get remoteScan => 'Varat arī noskenēt šo kodu ar tālruņa kameru.';

  @override
  String get remoteQrCode => 'QR kods tālruņa savienošanai';

  @override
  String remoteAddressHere(String address) {
    return 'Vai tālrunis neatrod šo ierīci? Ievadiet tālrunī šo adresi: $address';
  }

  @override
  String get remoteCodeSpent => 'Ievadīts pārāk daudz nepareizu kodu.';

  @override
  String get remotePhones => 'Tālruņi';

  @override
  String get remotePhoneUnnamed => 'Tālrunis';

  @override
  String get remoteForgetPhone =>
      'Tālrunis nevarēs vadīt SkyStream šajā ierīcē, kamēr to nesavienosiet no jauna.';

  @override
  String get remoteForgetDevice =>
      'Šis tālrunis nevarēs vadīt SkyStream tajā ierīcē, kamēr to nesavienosiet no jauna.';

  @override
  String get remoteNotSeen =>
      'Tālruņi paši nevar atrast šo ierīci. Ievadiet tās adresi tālrunī.';

  @override
  String get remoteNotAllowed =>
      'SkyStream nav atļauts meklēt ierīces jūsu tīklā. Atļaujiet to šīs ierīces iestatījumos, sadaļā “Lokālais tīkls” (Local Network).';

  @override
  String get remoteNotOpened => 'Neizdevās ieslēgt vadību ar tālruni.';

  @override
  String get remoteNoNetwork => 'Šī ierīce nav mājas tīklā.';

  @override
  String get remoteWindows =>
      'Vai neviens tālrunis nevar savienoties? Iestatiet šo tīklu sistēmā Windows kā privātu. Ja ar to nepietiek, administratoram ugunsmūrī jāatļauj SkyStream.';

  @override
  String get remoteYourDevices => 'Jūsu ierīces';

  @override
  String get remoteNearby => 'Šajā tīklā';

  @override
  String get remoteLooking => 'Tiek meklēti TV un datori…';

  @override
  String remoteHowTo(String settings, String page) {
    return 'TV vai datorā atveriet SkyStream, pēc tam $settings › $page un ieslēdziet šo funkciju. Abām ierīcēm jābūt vienā Wi-Fi tīklā. Tīklos, kas ierīces nošķir citu no citas, piemēram, viesnīcās, tas nedarbojas.';
  }

  @override
  String get remoteTypeAddress => 'Ievadīt adresi';

  @override
  String get remoteTypeAddressLine => 'Tā ir redzama TV vai datorā zem koda';

  @override
  String get remoteAddress => 'Adrese';

  @override
  String get remoteAddressWrong => 'Tā nav adrese mājas tīklā';

  @override
  String get remoteNobodyThere => 'SkyStream šajā adresē neatbild';

  @override
  String remoteCodeHelp(String name) {
    return 'Ievadiet sešus ciparus, ko rāda ierīce $name.';
  }

  @override
  String get remoteConnect => 'Savienot';

  @override
  String remoteInvite(String name) {
    return 'Vai savienot šo tālruni ar ierīci $name?';
  }

  @override
  String get remoteInviteBody => 'Tad tālrunis varēs tur vadīt SkyStream.';

  @override
  String remoteInviteKnown(String name) {
    return 'Ierīce $name jau ir savienota. Savienojiet to vēlreiz tikai tad, ja tikko noskenējāt kodu no tās ekrāna.';
  }

  @override
  String get remoteWrongCode =>
      'Kods nav pareizs. Paskatieties ekrānā un ievadiet to vēlreiz.';

  @override
  String remoteShowsNone(String name, String settings, String page) {
    return 'Ierīce $name pašlaik nerāda kodu. Atveriet tajā $settings › $page.';
  }

  @override
  String remoteBusy(String name) {
    return 'Ierīce $name pašlaik savienojas ar citu tālruni. Pēc brīža mēģiniet vēlreiz.';
  }

  @override
  String remoteForgotten(String name) {
    return 'Ierīce $name vairs nepazīst šo tālruni. Savienojiet to vēlreiz.';
  }

  @override
  String remoteVersions(String name) {
    return 'Atjauniniet SkyStream šajā tālrunī un ierīcē $name.';
  }

  @override
  String remoteConnecting(String name) {
    return 'Notiek savienošana ar ierīci $name…';
  }

  @override
  String remotePlayingOn(String name) {
    return 'Tiek atskaņots ierīcē $name';
  }

  @override
  String remoteTitleLooking(String title) {
    return 'Tiek meklēts “$title”…';
  }

  @override
  String remoteTitleMissing(String title) {
    return 'Nevienā no jūsu paplašinājumiem nav “$title”.';
  }

  @override
  String get remoteButtons => 'Pogas';

  @override
  String get remoteKeyboard => 'Tastatūra';

  @override
  String remoteTypeOn(String name) {
    return 'Rakstīt ierīcē $name';
  }

  @override
  String get remoteTypeHidden =>
      'Tur jau ievadītais teksts šeit netiek rādīts.';

  @override
  String get remoteUp => 'Uz augšu';

  @override
  String get remoteDown => 'Uz leju';

  @override
  String get profiles => 'Profili';

  @override
  String get profilesLine => 'Katram sava vēsture un grāmatzīmes';

  @override
  String get profilesNote =>
      'Katram profilam ir sava vēsture, grāmatzīmes un skatīšanās uzskaites konti.';

  @override
  String get profilesSwitch =>
      'Lai pārslēgtu profilu, nospiediet attēlu lapas “Sākums” augšpusē.';

  @override
  String get profileSwitch => 'Pārslēgt profilu';

  @override
  String get profileWho => 'Kas skatās?';

  @override
  String get profileAdd => 'Pievienot profilu';

  @override
  String get profilesEdit => 'Rediģēt profilus';

  @override
  String get profileEdit => 'Rediģēt profilu';

  @override
  String get profileFirst => '1. profils';

  @override
  String profileLocked(String name) {
    return '$name, jāievada PIN';
  }

  @override
  String get profileName => 'Vārds';

  @override
  String get profileNameNeeded => 'Ievadiet vārdu';

  @override
  String profileNameLong(int count) {
    return 'Ne vairāk par $count rakstzīmēm';
  }

  @override
  String profilesFull(int count) {
    return 'Šajā ierīcē var būt ne vairāk par $count profiliem';
  }

  @override
  String get profilePin => 'PIN';

  @override
  String get profilePinAsked => 'Jāievada, atverot šo profilu';

  @override
  String get profilePinChange => 'Mainīt PIN';

  @override
  String profilePinOf(String name) {
    return 'Profila $name PIN';
  }

  @override
  String get profilePinChoose => 'Izvēlieties PIN';

  @override
  String get profilePinAgain => 'Ievadiet to vēlreiz';

  @override
  String get profilePinDiffers =>
      'Ievadītie PIN nesakrīt. Izvēlieties vēlreiz.';

  @override
  String get profilePinNote => 'Četri cipari';

  @override
  String profilePinWrong(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Nepareizs PIN. Atlikuši $count mēģinājumi',
      one: 'Nepareizs PIN. Atlicis $count mēģinājums',
      zero: 'Nepareizs PIN. Atlikuši $count mēģinājumi',
    );
    return '$_temp0';
  }

  @override
  String profilePinWait(String time) {
    return 'Pārāk daudz nepareizu PIN. Mēģiniet vēlreiz pēc $time';
  }

  @override
  String profilePinDigits(int count, int all) {
    return '$count no $all cipariem';
  }

  @override
  String get profilePinDelete => 'Dzēst pēdējo ciparu';

  @override
  String get profilePinForgot => 'Aizmirsāt PIN?';

  @override
  String profileForgetTitle(String name) {
    return 'Vai noņemt profilu $name no šīs ierīces?';
  }

  @override
  String profileEmptyTitle(String name) {
    return 'Vai iztukšot profilu $name šajā ierīcē?';
  }

  @override
  String get profileForgetBody =>
      'Aizmirstu PIN nevar ne parādīt, ne izlaist. Šī darbība no šīs ierīces izdzēsīs profila vēsturi, grāmatzīmes, atzīmes “Noskatīts” un skatīšanās uzskaites pakalpojumu pierakstīšanās datus.';

  @override
  String get profileForget => 'Noņemt';

  @override
  String get profileEmpty => 'Iztukšot';

  @override
  String get profileDelete => 'Dzēst profilu';

  @override
  String profileDeleteTitle(String name) {
    return 'Vai dzēst profilu $name?';
  }

  @override
  String get profilesResetOthers =>
      'Pārējie profili šajā ierīcē tiks dzēsti kopā ar visu, kas tajos ir.';

  @override
  String get profileDeleteBody =>
      'Šī darbība izdzēsīs profila vēsturi, grāmatzīmes, atzīmes “Noskatīts” un skatīšanās uzskaites pakalpojumu pierakstīšanās datus, arī citās jūsu ierīcēs, ja tās tiek sinhronizētas.';

  @override
  String get profileKeptApart => 'Glabājas atsevišķi';

  @override
  String get profileOwnHistory => 'Vēsture, grāmatzīmes, atzīmes “Noskatīts”';

  @override
  String get profileOwnHistoryNote => 'Katram profilam savas';

  @override
  String get profileOwnTrackers => 'Skatīšanās uzskaites konti';

  @override
  String get profileShared =>
      'Paplašinājumi, lejupielādes un lietotnes iestatījumi ir kopīgi visiem, kas lieto šo ierīci.';

  @override
  String get profilePinIsALock =>
      'PIN neļauj citiem atvērt profilu. Tas neko nešifrē.';

  @override
  String get profileFaceSmile => 'Smaids';

  @override
  String get profileFaceLaugh => 'Smiekli';

  @override
  String get profileFaceShades => 'Saulesbrilles';

  @override
  String get profileFaceSurprise => 'Pārsteigums';

  @override
  String get profileFaceSquint => 'Cieši aizvērtas acis';

  @override
  String get profileFaceWink => 'Piemiegta acs';

  @override
  String get profileFaceSleep => 'Miegs';

  @override
  String get profileFaceTongue => 'Izbāzta mēle';

  @override
  String get backupAndSync => 'Dublējums un sinhronizācija';

  @override
  String get backupAndSyncLine =>
      'Saglabājiet savus datus failā vai atjaunojiet tos no tā';

  @override
  String get backupAndSyncLineBoth => 'Jūsu dati visās jūsu ierīcēs vai failā';

  @override
  String get backup => 'Dublējums';

  @override
  String get backupSave => 'Saglabāt dublējumu';

  @override
  String get backupSaveLine =>
      'Vēsture, grāmatzīmes, paplašinājumi un iestatījumi vienā failā';

  @override
  String get backupRestoreFrom => 'Atjaunot no faila';

  @override
  String get backupRestoreFromLine => 'Vispirms redzēsiet, kas tajā ir';

  @override
  String get backupUndo => 'Atsaukt pēdējo atjaunošanu';

  @override
  String get backupUndoLine => 'Pieejams līdz SkyStream aizvēršanai';

  @override
  String get backupProtect => 'Aizsargāt ar paroli';

  @override
  String get backupOpenNote =>
      'Failu var izlasīt ikviens, kam tas ir. Tāpēc tajā nebūs jūsu pierakstīšanās datu, API atslēgu, papildinājumu adrešu un paplašinājumu saglabāto datu.';

  @override
  String get backupSealedNote =>
      'Failā būs viss, arī jūsu pierakstīšanās dati. Bez paroles neviens to nevarēs atvērt. Paroli nevar atiestatīt.';

  @override
  String get backupPasswordAgain => 'Parole vēlreiz';

  @override
  String backupPasswordShort(int count) {
    return 'Vismaz $count rakstzīmes';
  }

  @override
  String get backupPasswordDiffers => 'Paroles nesakrīt';

  @override
  String get backupNobody => 'Atlasiet profilu';

  @override
  String get backupSaveShort =>
      'Dažus pierakstīšanās datus vai atslēgas neizdevās nolasīt, un failā to nav.';

  @override
  String get backupSaved => 'Dublējums saglabāts';

  @override
  String get backupSaveFailed => 'Neizdevās saglabāt dublējumu';

  @override
  String backupNoneFound(String folder) {
    return 'SkyStream mapē $folder neredz nevienu dublējumu';
  }

  @override
  String get backupOtherFile => 'Izvēlēties citu failu';

  @override
  String get backupNoWindow => 'Šajā ierīcē nav loga, kurā izvēlēties failu.';

  @override
  String get backupNotOne => 'Šis fails nav SkyStream dublējums.';

  @override
  String get backupNewer =>
      'Šis dublējums ir no jaunākas SkyStream versijas. Vispirms atjauniniet lietotni.';

  @override
  String get backupDamaged => 'Šis dublējums ir bojāts vai nepilnīgs.';

  @override
  String get backupTooLarge => 'Dublējumam tas ir pārāk liels.';

  @override
  String get backupOpenHelp =>
      'Šis dublējums ir aizsargāts. Ievadiet paroli, ar kuru tas saglabāts.';

  @override
  String get backupOpen => 'Atvērt dublējumu';

  @override
  String get backupWrongPassword => 'Tā nav šī dublējuma parole';

  @override
  String get backupRestore => 'Atjaunot';

  @override
  String backupFrom(String system, String date) {
    return 'SkyStream dublējums no sistēmas $system, $date';
  }

  @override
  String backupFromDate(String date) {
    return 'SkyStream dublējums, $date';
  }

  @override
  String get backupTrust =>
      'Atjaunojiet tikai savu dublējumu vai tādu, kuram uzticaties.';

  @override
  String get backupHistory => 'Vēsture un atzīmes “Noskatīts”';

  @override
  String backupTitles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count nosaukumi',
      one: '$count nosaukums',
      zero: '$count nosaukumi',
    );
    return '$_temp0';
  }

  @override
  String backupEpisodes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sērijas',
      one: '$count sērija',
      zero: '$count sērijas',
    );
    return '$_temp0';
  }

  @override
  String backupRepositories(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count repozitoriji',
      one: '$count repozitorijs',
      zero: '$count repozitoriji',
    );
    return '$_temp0';
  }

  @override
  String get backupSettingsHold => 'Atskaņotājs, subtitri, tīkls un citi';

  @override
  String get backupAccountsHold =>
      'Pierakstīšanās dati, paroles un API atslēgas';

  @override
  String get backupAccountsNone => 'Tikai dublējumā ar paroli';

  @override
  String get backupNone => 'Šajā dublējumā nav';

  @override
  String get backupHere => 'Pašreizējie dati šajā ierīcē';

  @override
  String get backupKeep => 'Paturēt un pievienot';

  @override
  String get backupKeepNote =>
      'Viss, kas šeit ir, paliks. Ja kaut kas ir abās vietās, noteicošais ir jaunākais.';

  @override
  String get backupReplace => 'Aizstāt';

  @override
  String get backupNotWhole =>
      'Daļas šī faila trūkst vai to nevar nolasīt. Tāpēc failu var tikai pievienot tam, kas šeit jau ir, un nekas netiks aizstāts.';

  @override
  String get backupReplaceNote =>
      'Tas, ko atlasīsiet, kļūs tāds, kāds tas ir dublējumā. Tas, kā dublējumā nav, šajā ierīcē tiks dzēsts.';

  @override
  String get backupReplaceTitle => 'Vai aizstāt to, kas šeit ir?';

  @override
  String get backupCanUndo => 'To varat atsaukt, līdz SkyStream tiek aizvērts.';

  @override
  String get backupRestored => 'Dublējums atjaunots';

  @override
  String backupAdded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Pievienoti $count ieraksti',
      one: 'Pievienots $count ieraksts',
      zero: 'Pievienoti $count ieraksti',
    );
    return '$_temp0';
  }

  @override
  String backupChanged(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Mainīti $count ieraksti',
      one: 'Mainīts $count ieraksts',
      zero: 'Mainīti $count ieraksti',
    );
    return '$_temp0';
  }

  @override
  String backupRemoved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Dzēsti $count ieraksti',
      one: 'Dzēsts $count ieraksts',
      zero: 'Dzēsti $count ieraksti',
    );
    return '$_temp0';
  }

  @override
  String get backupNothingNew => 'Viss šeit jau bija.';

  @override
  String backupUnread(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Neizdevās nolasīt $count ierakstus.',
      one: 'Neizdevās nolasīt $count ierakstu.',
      zero: 'Neizdevās nolasīt $count ierakstus.',
    );
    return '$_temp0';
  }

  @override
  String backupAddonsByHand(String names) {
    return 'Šos repozitorijus un papildinājumus pievienojiet vēlreiz manuāli, jo to adrešu failā nav: $names';
  }

  @override
  String get backupStartsAnew =>
      'SkyStream tagad tiks restartēts, lai pierakstīšanās dati sāktu darboties.';

  @override
  String get backupRestoreFailed =>
      'Neizdevās atjaunot visu. Mēģiniet vēlreiz vai atsauciet to sadaļā “Dublējums un sinhronizācija”.';

  @override
  String get backupUndoTitle => 'Vai atsaukt pēdējo atjaunošanu?';

  @override
  String get backupUndoBody =>
      'Viss, ko dublējums pievienoja vai mainīja, atgriezīsies iepriekšējā stāvoklī. Jūsu vēlāk veiktās izmaiņas paliks. Paliks arī instalētie paplašinājumi.';

  @override
  String get backupUndoKeepsAccounts =>
      'Pierakstīšanās dati paliks tādi, kādi tie ir tagad, jo pirms atjaunošanas visus neizdevās nolasīt.';

  @override
  String get backupUndone => 'Atjaunošana atsaukta';

  @override
  String get collections => 'Kolekcijas';

  @override
  String get collectionsAllBookmarks => 'Visas grāmatzīmes';

  @override
  String get collectionNew => 'Jauna kolekcija';

  @override
  String get collectionAdd => 'Pievienot kolekcijai';

  @override
  String collectionTitles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count nosaukumi',
      one: '$count nosaukums',
      zero: '$count nosaukumi',
    );
    return '$_temp0';
  }

  @override
  String get collectionName => 'Nosaukums';

  @override
  String collectionNameFault(int count) {
    return 'Ievadiet nosaukumu, ne garāku par $count rakstzīmēm.';
  }

  @override
  String get collectionRename => 'Pārdēvēt';

  @override
  String get collectionChangeOrder => 'Mainīt secību';

  @override
  String get collectionOrderByRemote =>
      'Nospiediet OK, lai paņemtu nosaukumu, pārvietojiet to ar bultiņām un vēlreiz nospiediet OK.';

  @override
  String get fieldPressOk => 'Nospiediet OK, lai rakstītu';

  @override
  String get collectionOrderByHand =>
      'Velciet nosaukumus, lai sakārtotu tos vēlamajā secībā.';

  @override
  String collectionPlace(int number, int count) {
    return '$number no $count';
  }

  @override
  String collectionDeleteAsk(String name) {
    return 'Vai dzēst kolekciju “$name”?';
  }

  @override
  String get collectionDeleteKeeps => 'Tās saturs paliks jūsu grāmatzīmēs.';

  @override
  String get collectionTakeOut => 'Noņemt no šīs kolekcijas';

  @override
  String collectionAdded(String name) {
    return 'Pievienots kolekcijai “$name”';
  }

  @override
  String collectionTakenOut(String name) {
    return 'Noņemts no kolekcijas “$name”';
  }

  @override
  String get collectionEmpty =>
      'Lai pievienotu nosaukumu, tā izvēlnē izvēlieties “Pievienot kolekcijai”.';

  @override
  String get sync => 'Sinhronizācija';

  @override
  String get syncLine =>
      'Vēsture, grāmatzīmes, atzīmes “Noskatīts”, paplašinājumi un iestatījumi. Viss tiek šifrēts, pirms tas atstāj šo ierīci.';

  @override
  String get syncLater =>
      'Serveris pašlaik nav sasniedzams. Lietotne pati mēģinās vēlreiz.';

  @override
  String get syncWaiting =>
      'Ierīce savienota. Atveriet SkyStream arī savā otrā ierīcē, lai tās dati varētu nonākt šeit.';

  @override
  String get syncGone =>
      'Sinhronizācija ir beigusies: tā tika izbeigta citā ierīcē vai arī šī ierīce ilgi netika lietota. Viss, kas ir šeit, paliks. Lai turpinātu, ieslēdziet sinhronizāciju no jauna vai ievadiet kodu.';

  @override
  String get syncTooOld =>
      'Citā ierīcē ir jaunāka SkyStream versija. Lai turpinātu sinhronizēt, atjauniniet lietotni arī šajā ierīcē.';

  @override
  String get syncStuck =>
      'Sinhronizācija nevar turpināties: šīs ierīces paroļu glabātuve ir bloķēta vai ierīcē vairs nav vietas. Lietotne pati mēģinās vēlreiz.';

  @override
  String get syncHeld =>
      'Sinhronizācija ir uz laiku apturēta, jo iepriekšējā reizē SkyStream netika pareizi palaists. Aizveriet lietotni, atveriet to no jauna un tad mēģiniet vēlreiz.';

  @override
  String get syncNotKept =>
      'Šī ierīce nevarēja saglabāt sinhronizācijas atslēgu. Iespējams, ierīces paroļu glabātuve ir bloķēta: atbloķējiet to vai restartējiet ierīci un tad mēģiniet vēlreiz.';

  @override
  String get syncKeyUnprotected =>
      'Šīs ierīces aizsargātā krātuve nepieņem SkyStream sinhronizācijas atslēgu, tāpēc tā tiek glabāta lietotnes iestatījumu failā. Ikviens, kas nolasa šo failu (Mac datorā to var arī citas programmas), var redzēt un mainīt to, kas jūsu ierīcēm ir kopīgs.';

  @override
  String get syncYourDevices => 'Jūsu ierīces';

  @override
  String syncSynced(String when) {
    return 'Sinhronizēts $when';
  }

  @override
  String get syncThisDevice => 'Šī ierīce';

  @override
  String get syncPhone => 'Tālrunis';

  @override
  String get syncTablet => 'Planšetdators';

  @override
  String get syncTv => 'TV';

  @override
  String get syncComputer => 'Dators';

  @override
  String get syncAdd => 'Pievienot ierīci';

  @override
  String get syncAddLine => 'Parāda kodu, ko noskenēt vai ievadīt';

  @override
  String get syncPicture => 'QR kods, un tam blakus tas pats kods ievadīšanai';

  @override
  String get syncScan => 'Noskenējiet šo QR kodu ar otru ierīci';

  @override
  String syncOrType(String settings, String page, String enter) {
    return 'Vai arī atveriet tur $settings › $page › $enter un ievadiet šo kodu:';
  }

  @override
  String get syncOnce => 'Derīgs tikai vienu reizi, nākamās 10 minūtes';

  @override
  String get syncRanOut => 'Šī koda derīgums ir beidzies.';

  @override
  String syncCame(String name) {
    return 'Ierīce $name ir savienota';
  }

  @override
  String get syncEnter => 'Ievadīt kodu';

  @override
  String get syncEnterLine => 'No ierīces, kurā ir jūsu dati';

  @override
  String syncEnterHelp(String settings, String page, String add) {
    return 'Ierīcē, kurā ir jūsu dati, atveriet $settings › $page › $add. Tur redzamo kodu ievadiet šeit.';
  }

  @override
  String get syncConnecting =>
      'Notiek savienošana… Tas var ilgt dažas sekundes.';

  @override
  String get syncCodeShort => 'Kodā ir 12 rakstzīmes: burti un cipari';

  @override
  String get syncCodeWrong =>
      'Šis kods nedarbojas vai vairs nav derīgs. Katrs kods ir derīgs tikai vienu reizi, 10 minūtes: otrā ierīcē atveriet jaunu kodu.';

  @override
  String get syncTooMany =>
      'Pārāk daudz mēģinājumu no jūsu tīkla. Pagaidiet stundu un tad mēģiniet vēlreiz.';

  @override
  String get syncTooManyToday =>
      'Šodien no jūsu tīkla ir bijis pārāk daudz mēģinājumu. Mēģiniet vēlreiz rīt.';

  @override
  String get syncFull =>
      'Serverī pašlaik nav vietas jaunām ierīcēm. Mēģiniet vēlreiz citā dienā.';

  @override
  String get syncUnreachable =>
      'Serveris nav sasniedzams. Pārbaudiet savienojumu vai vēlāk mēģiniet vēlreiz. Nekas netika mainīts.';

  @override
  String get syncAskTitle =>
      'Vai kopīgot datus ar ierīcēm, kas saistītas ar šo kodu?';

  @override
  String get syncAskShared =>
      'Turpmāk šai ierīcei un ar kodu saistītajām ierīcēm būs kopīga vēsture, grāmatzīmes, atzīmes “Noskatīts”, profili, paplašinājumi un iestatījumi.';

  @override
  String get syncAskHistories =>
      'Šīs ierīces vēsture un pārējo ierīču vēsture tiks apvienotas, un tās vairs nevarēs atdalīt.';

  @override
  String syncAskProfile(String name) {
    return 'Profils $name un pārējo ierīču pirmais profils kļūs par vienu profilu. Abu profilu vēstures tiks apvienotas, un tās vairs nevarēs atdalīt.';
  }

  @override
  String get syncAskStays =>
      'Pierakstīšanās dati, atslēgas, paroles un lejupielādes paliek šajā ierīcē.';

  @override
  String get syncAskOwn =>
      'Turpiniet tikai tad, ja šis kods ir redzams jūsu pašu ierīcē, kas ir jūsu priekšā. Ja kodu jums kāds atsūtīja, šī persona redzētu, ko jūs skatāties, un varētu to mainīt, un šīs personas paplašinājumi nonāktu šajā ierīcē.';

  @override
  String get syncConnect => 'Savienot';

  @override
  String get syncJoined =>
      'Ierīce savienota. Dati no citām jūsu ierīcēm tiek saņemti fonā.';

  @override
  String get syncAlready => 'Šī ierīce jau tiek sinhronizēta ar citām';

  @override
  String syncAlreadyLine(String sync) {
    return 'Lai šo ierīci savienotu ar citām ierīcēm, vispirms šeit izslēdziet “$sync”.';
  }

  @override
  String get syncOffTitle => 'Vai izslēgt sinhronizāciju?';

  @override
  String get syncOffLine =>
      'Viss, kas ir šajā ierīcē, paliks šeit, un pārējās ierīces turpinās sinhronizēties bez šīs ierīces. Varat arī izbeigt sinhronizāciju visās ierīcēs: tad tiks dzēsts tas, ko glabā serveris.';

  @override
  String get syncOffHere => 'Tikai šeit';

  @override
  String get syncOffAll => 'Visās ierīcēs';

  @override
  String get syncAddons => 'Jāpievieno manuāli';

  @override
  String syncAddonsBody(String page, String names) {
    return 'To adresēs var būt personiska atslēga, tāpēc tie netiek sinhronizēti. Pievienojiet tos sadaļā $page: $names';
  }

  @override
  String get backupOthersToo =>
      'Mainīsies arī citas jūsu ierīces, kas tiek sinhronizētas ar šo.';

  @override
  String backupSyncIsEasier(String sync) {
    return 'Lai pārnestu datus uz citu ierīci, vienkāršāk ir izmantot “$sync”: fails nav vajadzīgs.';
  }

  @override
  String get settingsResetEndsSync =>
      'Sinhronizācija šajā ierīcē beigsies. Citās jūsu ierīcēs paliks viss, kas tajās ir.';

  @override
  String get backupUndoConfirm => 'Atsaukt atjaunošanu';

  @override
  String get discordStatus => 'Discord statuss';

  @override
  String get discordStatusLine =>
      'Rāda draugiem pakalpojumā Discord, ko jūs skatāties';

  @override
  String get forYou => 'Ieteikumi jums';

  @override
  String get forYouLine =>
      'Sadaļa sākuma ekrānā, kas veidota pēc skatītā un grāmatzīmēm';

  @override
  String get notInterested => 'Neinteresē';

  @override
  String accountPageHelpOpen(String service) {
    return 'Atveriet $service lapu un atļaujiet tur SkyStream piekļuvi.';
  }

  @override
  String get accountPageHelpTv =>
      'Noskenējiet QR kodu ar tālruni vai atveriet adresi jebkurā ierīcē. Pēc tam atļaujiet tur SkyStream piekļuvi.';

  @override
  String accountPageNoBrowser(String address) {
    return 'Pārlūks netika atvērts. Atveriet $address jebkurā ierīcē.';
  }

  @override
  String get accountTmdbKeeps =>
      'Jūsu skatāmo saraksts un vērtējumi paliks pakalpojumā TMDB.';

  @override
  String get tmdbWatchlist => 'TMDB skatāmo saraksts';

  @override
  String get tmdbWatchlistAdd => 'Pievienot TMDB skatāmo sarakstam';

  @override
  String get tmdbWatchlistRemove => 'Noņemt no TMDB skatāmo saraksta';

  @override
  String get tmdbWatchlistEmpty =>
      'Lai pievienotu nosaukumu, tā izvēlnē izvēlieties “Pievienot TMDB skatāmo sarakstam”.';

  @override
  String get tmdbRate => 'Novērtēt vietnē TMDB';

  @override
  String get tmdbRatingRemove => 'Noņemt vērtējumu';

  @override
  String get tmdbRatingRemoved => 'Vērtējums noņemts';

  @override
  String tmdbStars(int count) {
    return '$count no 10 zvaigznēm';
  }

  @override
  String get debridServiceNames => 'Real-Debrid, AllDebrid, TorBox';

  @override
  String get importNewsDone => 'Tagad viss ir šeit';

  @override
  String get importNewsNotThisTime => 'Arī šoreiz neizdevās';

  @override
  String get importNewsStartsAnew =>
      'SkyStream tagad tiks restartēts, lai parādītu pārnesto.';

  @override
  String get titleOfflineSaved => 'Bezsaistē · jūsu lejupielādes';

  @override
  String get server => 'Serveris';

  @override
  String get serverLineOurs =>
      'Sinhronizācija un kopīgi seansi notiek caur SkyStream serveri';

  @override
  String serverLineOwn(String server) {
    return 'Sinhronizācija un kopīgi seansi notiek caur $server';
  }

  @override
  String get serverLineNone =>
      'Sinhronizācijai un kopīgiem seansiem: savs serveris';

  @override
  String get serverHelp =>
      'SkyStream visu šifrē, pirms tas atstāj šo ierīci. Ja nevēlaties izmantot SkyStream serveri, varat bez maksas izveidot tīmeklī savu.';

  @override
  String get serverGuide => 'Kā to izveidot';

  @override
  String get serverUse => 'Izmantot šo serveri';

  @override
  String get serverUseOurs => 'Izmantot SkyStream serveri';

  @override
  String get serverWantsHttps =>
      'Ārpus mājas tīkla adresei jāsākas ar https://.';

  @override
  String get serverNotReached =>
      'Serveris neatbild. Pārbaudiet adresi un savienojumu.';

  @override
  String get serverOther =>
      'Šajā adresē kaut kas ir, bet tas nav SkyStream paredzēts serveris.';

  @override
  String get serverUnready =>
      'Šis serveris nav pilnībā iestatīts vai ir pārāk vecs. Datorā vēlreiz palaidiet tā iestatīšanu.';

  @override
  String get serverMoveTitle =>
      'Vai pamest šīs ierīces pašreizējo sinhronizāciju?';

  @override
  String get serverMoveBody =>
      'Šī ierīce sāks jaunu sinhronizāciju caur otru serveri. Viss, kas ir šajā ierīcē, paliks. Pārējās jūsu ierīces turpinās kopā sinhronizēties bez šīs. Pēc tam pievienojiet tās jaunajai sinhronizācijai.';

  @override
  String syncAskServer(String server) {
    return 'Pārējo ierīču sinhronizācija notiek caur serveri $server, nevis caur SkyStream serveri. Arī šī ierīce tad izmantos to serveri, arī kopīgiem seansiem.';
  }

  @override
  String get syncAskServerOurs =>
      'Pārējo ierīču sinhronizācija notiek caur SkyStream serveri. Šī ierīce tad atkal izmantos to, arī kopīgiem seansiem.';

  @override
  String syncOtherServer(String server) {
    return 'Ja otra jūsu ierīce izmanto citu serveri, vispirms šeit sadaļā “$server” izvēlieties to pašu.';
  }

  @override
  String syncAddServer(String row, String server) {
    return 'Ja ievadāt kodu, vispirms tur sadaļā “$row” ievadiet šo serveri: $server';
  }

  @override
  String partyAskTitle(String server) {
    return 'Vai izveidot savienojumu ar $server?';
  }

  @override
  String get partyAskBody =>
      'Šis kopīgais seanss nav SkyStream serverī, bet gan serverī, ko kāds uztur pats. Tā uzturētājs redz jūsu interneta adresi un to, kad piedalāties, bet neredz nosaukumus, vārdus un ziņas. Turpiniet tikai tad, ja zināt, kurš jūs uzaicināja.';

  @override
  String partyOn(String server) {
    return 'Šis kopīgais seanss ir serverī $server.';
  }

  @override
  String get partyInviteLine =>
      'Nosūtiet pārējiem uzaicinājumu vai ļaujiet viņiem noskenēt attēlu. Ar kodu vien nepietiek.';

  @override
  String get partyInviteCopy => 'Kopēt uzaicinājumu';

  @override
  String partyInvitationLink(String title, String link) {
    return 'Skaties kopā ar mani “$title” lietotnē SkyStream. Atver šo saiti vai atver lietotnē SkyStream sadaļu “Iestatījumi”, izvēlies “Pievienoties ar kodu” un ielīmē to tur: $link';
  }

  @override
  String get partyPasteInvitation =>
      'Ja seanss ir atsevišķā serverī, ielīmējiet šeit visu uzaicinājumu.';

  @override
  String get partyTryOurs => 'Meklēt SkyStream serverī';

  @override
  String get titleDownloadOnMobileData => 'Jūs izmantojat mobilos datus.';
}
