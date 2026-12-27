// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Turkish (`tr`).
class AppLocalizationsTr extends AppLocalizations {
  AppLocalizationsTr([String locale = 'tr']) : super(locale);

  @override
  String get appTitle => 'SkyStream';

  @override
  String get languageName => 'Türkçe';

  @override
  String get home => 'Ana Sayfa';

  @override
  String get search => 'Ara';

  @override
  String get explore => 'Keşfet';

  @override
  String get exploreAnime => 'Anime keşfet';

  @override
  String get library => 'Kütüphane';

  @override
  String get settings => 'Ayarlar';

  @override
  String get extensions => 'Eklentiler';

  @override
  String get retry => 'Yeniden Dene';

  @override
  String get factoryReset => 'Tümünü Sıfırla';

  @override
  String get startupError => 'Başlatma Hatası';

  @override
  String get general => 'Genel';

  @override
  String get recordWatchHistory => 'İzleme Geçmişini Kaydet';

  @override
  String get fullScreenMode => 'Tam Ekran';

  @override
  String get defaultHomeScreen => 'Varsayılan Ana Ekran';

  @override
  String get player => 'Oynatıcı';

  @override
  String get defaultPlayer => 'Varsayılan Oynatıcı';

  @override
  String get leftGesture => 'Sol Hareket';

  @override
  String get rightGesture => 'Sağ Hareket';

  @override
  String get doubleTapToSeek => 'İleri/Geri Sarmak İçin Çift Tıkla';

  @override
  String get swipeToSeek => 'İleri/Geri Sarmak İçin Kaydır';

  @override
  String get seekDuration => 'Atlama Süresi';

  @override
  String get defaultResizeMode => 'Varsayılan Boyutlandırma Modu';

  @override
  String get hardwareDecoding => 'Donanım Dekoderi';

  @override
  String get network => 'Ağ';

  @override
  String get dnsOverHttps => 'HTTPS üzerinden DNS (DoH)';

  @override
  String get dohProvider => 'DoH Sağlayıcısı';

  @override
  String get githubProxy => 'GitHub vekil sunucusu';

  @override
  String get githubProxySubtitle =>
      'Servis sağlayıcı engellerini aşmak için eklenti indirmelerini jsDelivr üzerinden yönlendir.';

  @override
  String get manageExtensions => 'Eklentileri Yönet';

  @override
  String get resetDataKeepExtensions => 'Verileri Sıfırla (Eklentileri Koru)';

  @override
  String get developer => 'Geliştirici';

  @override
  String get developerOptions => 'Geliştirici Seçenekleri';

  @override
  String get about => 'Hakkında';

  @override
  String get version => 'Sürüm';

  @override
  String get openSourceLicences => 'Açık kaynak lisansları';

  @override
  String get openSourceLicencesSubtitle =>
      'SkyStream, GNU GPL v3 lisanslı özgür bir yazılımdır';

  @override
  String get appLegalese =>
      'Telif hakkı © 2025–2026 SkyStream\'e katkıda bulunanlar.\nSkyStream özgür bir yazılımdır: GNU Genel Kamu Lisansı sürüm 3 koşullarına göre yeniden dağıtabilir ve değiştirebilirsiniz. HİÇBİR GARANTİ VERİLMEZ. Kaynak kodu github.com/akashdh11/skystream adresindedir.';

  @override
  String get enabled => 'Etkin';

  @override
  String get disabled => 'Devre Dışı';

  @override
  String get discord => 'Discord';

  @override
  String get discordSubtitle => 'Sunucumuza katılın';

  @override
  String get telegram => 'Telegram';

  @override
  String get telegramSubtitle => 'Kanalımıza katılın';

  @override
  String developedBy(String name) {
    return '$name tarafından geliştirildi';
  }

  @override
  String get system => 'Sistem';

  @override
  String get dark => 'Karanlık';

  @override
  String get light => 'Aydınlık';

  @override
  String get later => 'Sonra';

  @override
  String get updateNow => 'Şimdi Güncelle';

  @override
  String get save => 'Kaydet';

  @override
  String get cancel => 'İptal';

  @override
  String get close => 'Kapat';

  @override
  String get delete => 'Sil';

  @override
  String get viewDetails => 'Detayları Görüntüle';

  @override
  String get clearAll => 'Tümünü Temizle';

  @override
  String get all => 'Tümü';

  @override
  String get none => 'Hiçbiri';

  @override
  String get confirmDownload => 'İndirmeyi Onayla';

  @override
  String get downloadNow => 'Şimdi İndir';

  @override
  String get downloadUnavailable => 'İndirme Mevcut Değil';

  @override
  String get selectAnotherSource => 'Başka Bir Kaynak Seç';

  @override
  String get watchHistoryCleared => 'İzleme geçmişi temizlendi';

  @override
  String get downloadingUpdate => 'Güncelleme indiriliyor…';

  @override
  String updateAvailableTag(String tag) {
    return 'Güncelleme Mevcut: $tag';
  }

  @override
  String get selectProviderToStart =>
      'İzlemeye başlamak için bir sağlayıcı seçin';

  @override
  String get continueWatching => 'İzlemeye Devam Et';

  @override
  String get noInternetConnection => 'İnternet Bağlantısı Yok';

  @override
  String get goToDownloads => 'İndirilenlere Git';

  @override
  String get selectProvider => 'Sağlayıcı Seç';

  @override
  String get searchHint => 'Film, dizi ara…';

  @override
  String get recentSearches => 'Son aramalar';

  @override
  String removeFromSearchHistory(String query) {
    return '“$query” aramasını geçmişten kaldır';
  }

  @override
  String get noResultsFound => 'Sonuç bulunamadı.';

  @override
  String get popularMovies => 'Popüler Filmler';

  @override
  String get popularTVShows => 'Popüler Diziler';

  @override
  String get newMovies => 'Yeni Filmler';

  @override
  String get newTVShows => 'Yeni Diziler';

  @override
  String get featuredMovies => 'Öne Çıkan Filmler';

  @override
  String get featuredTVShows => 'Öne Çıkan Diziler';

  @override
  String get downloads => 'İndirilenler';

  @override
  String get bookmarks => 'Yer İmleri';

  @override
  String get noDownloadsYet => 'Henüz indirme yok';

  @override
  String get deleteAll => 'Tümünü Sil';

  @override
  String get completed => 'Tamamlandı';

  @override
  String get statusFinished => 'Bitti';

  @override
  String get statusFailed => 'Başarısız';

  @override
  String get statusCanceled => 'İptal Edildi';

  @override
  String get statusPaused => 'Duraklatıldı';

  @override
  String get language => 'Dil';

  @override
  String get english => 'İngilizce';

  @override
  String get hindi => 'Hintçe';

  @override
  String get kannada => 'Kannada';

  @override
  String get unknown => 'Bilinmiyor';

  @override
  String get on => 'Açık';

  @override
  String get off => 'Kapalı';

  @override
  String get resetDataSubtitle =>
      'Ayarları, yer imlerini ve geçmişi temizle, eklentileri koru';

  @override
  String get factoryResetSubtitle =>
      'Tüm verileri, ayarları ve eklentileri sil';

  @override
  String get developerOptionsSubtitle =>
      'Hata ayıklama araçları ve yerel oynatma';

  @override
  String get loading => 'Yükleniyor…';

  @override
  String get sec => 'sn';

  @override
  String get min => 'dk';

  @override
  String playerRewindSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count saniye geri',
      one: '1 saniye geri',
    );
    return '$_temp0';
  }

  @override
  String playerForwardSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count saniye ileri',
      one: '1 saniye ileri',
    );
    return '$_temp0';
  }

  @override
  String get builtInPlayer => 'Yerleşik oynatıcı';

  @override
  String get customNotSet => 'Özel (ayarlanmadı)';

  @override
  String get left => 'Sol';

  @override
  String get right => 'Sağ';

  @override
  String size(int size) {
    return 'Boyut: $size';
  }

  @override
  String get background => 'Arka Plan';

  @override
  String get customDohUrlLabel => 'Özel DoH URL';

  @override
  String get enterCustomDohUrl => 'Kendi DoH URL\'nizi girin';

  @override
  String get resetDataDialogTitle => 'Verileri Sıfırla?';

  @override
  String get resetDataDialogContent =>
      'Ayarlar, Yer İmleri ve Geçmiş temizlenecek. Kurulu Eklentileriniz SİLİNMEYECEK.';

  @override
  String get factoryResetDialogTitle => 'Tümü Sıfırlansın mı?';

  @override
  String get factoryResetDialogContent =>
      'HER ŞEY silinecek: Yer İmleri, Geçmiş, Ayarlar ve TÜM Eklentiler. Bu işlem geri alınamaz.';

  @override
  String get synopsis => 'Özet';

  @override
  String get noDescription => 'Açıklama mevcut değil.';

  @override
  String get videoAlreadyDownloadedPrompt =>
      'Bu video zaten indirildi. Ne yapmak istersiniz?';

  @override
  String get playNow => 'Şimdi Oynat';

  @override
  String get upNext => 'Sırada';

  @override
  String get no => 'Hayır';

  @override
  String get downloadPaused => 'İndirme Duraklatıldı';

  @override
  String get downloading => 'İndiriliyor';

  @override
  String get speed => 'Hız';

  @override
  String get remaining => 'Kalan';

  @override
  String get resume => 'Devam Et';

  @override
  String get pause => 'Duraklat';

  @override
  String get subtitles => 'Altyazılar';

  @override
  String get options => 'Seçenekler';

  @override
  String get noSubtitlesFound => 'Altyazı parçası bulunamadı';

  @override
  String get playbackSpeed => 'Oynatma Hızı';

  @override
  String get resetDelay => 'Gecikmeyi Sıfırla';

  @override
  String get resetToDefault => 'Varsayılana Sıfırla';

  @override
  String get fontSize => 'Yazı Tipi Boyutu';

  @override
  String get textColor => 'Metin Rengi';

  @override
  String get backgroundColor => 'Arka Plan Rengi';

  @override
  String get searchSubtitleNameHint => 'Altyazı adı ara…';

  @override
  String removeRepoConfirm(String repoName) {
    return '$repoName kaldırılsın mı?';
  }

  @override
  String get addRepository => 'Depo Ekle';

  @override
  String get installed => 'Kurulu';

  @override
  String get repositories => 'Depolar';

  @override
  String get install => 'Kur';

  @override
  String installFromThisRepositoryTitle(String pluginName) {
    return '$pluginName bu depodan kurulsun mu?';
  }

  @override
  String installFromThisRepositoryMessage(
    String source,
    String version,
    String repoName,
  ) {
    return 'Sizdeki kopya şu depodan geldi: $source. Yerine $repoName deposundaki $version sürümü kurulur ve bundan sonra güncellemeleri yalnızca $repoName deposundan gelir.';
  }

  @override
  String get error => 'Hata';

  @override
  String get ok => 'Tamam';

  @override
  String get movies => 'Filmler';

  @override
  String get series => 'Diziler';

  @override
  String get anime => 'Anime';

  @override
  String get liveStreams => 'Canlı TV';

  @override
  String get debug => 'HATA AYIKLAMA';

  @override
  String get startOver => 'Yeniden Başla';

  @override
  String get goBack => 'Geri Dön';

  @override
  String get restartApp => 'Uygulamayı Yeniden Başlat';

  @override
  String get resolving => 'Çözümleniyor…';

  @override
  String get downloaded => 'İndirildi';

  @override
  String get download => 'İndir';

  @override
  String get streamUrl => 'Yayın URL\'si';

  @override
  String get play => 'Oynat';

  @override
  String pausedAt(String time) {
    return '$time konumunda duraklatıldı';
  }

  @override
  String get confirmClearHistory =>
      'İzleme geçmişinden tüm öğeleri kaldırmak istediğinizden emin misiniz?';

  @override
  String seasonWithNumber(Object number) {
    return 'Sezon $number';
  }

  @override
  String get starting => 'Başlatılıyor…';

  @override
  String percentWatched(int percent) {
    return '%$percent izlendi';
  }

  @override
  String get sub => 'Altyazı';

  @override
  String get dub => 'Dublaj';

  @override
  String playEpisode(String label, Object season, Object episode) {
    return '$label S$season E$episode';
  }

  @override
  String playEpisodeOnly(String label, int episode) {
    return '$label E$episode';
  }

  @override
  String get debugTools => 'Hata Ayıklama Araçları';

  @override
  String get playLocalVideo => 'Yerel video dosyasını oynat';

  @override
  String get playLocalVideoSubtitle => 'Cihazdan herhangi bir videoyu oynat';

  @override
  String get streamUrlSubtitle => 'Ağ URL\'sinden oynat';

  @override
  String get streamTorrent => 'Torrent oynat';

  @override
  String get streamTorrentSubtitle =>
      'Oynatmak için yerel bir torrent dosyası seçin';

  @override
  String get enterVideoUrlHint => 'Video URL\'sini girin (http, magnet, vb.)';

  @override
  String get networkStream => 'Ağ Yayını';

  @override
  String removedFromHistory(String title) {
    return '$title geçmişten kaldırıldı';
  }

  @override
  String get custom => 'Özel';

  @override
  String get removeFromHistory => 'Geçmişten Kaldır';

  @override
  String get live => 'CANLI';

  @override
  String get volume => 'Ses';

  @override
  String get decrease => 'Azalt';

  @override
  String get increase => 'Artır';

  @override
  String get brightness => 'Parlaklık';

  @override
  String get fit => 'Sığdır';

  @override
  String get zoom => 'Yakınlaştır';

  @override
  String get stretch => 'Uzat';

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
    return '$playerName için Kaynak Seç';
  }

  @override
  String get goToExtensions => 'Uzantılara git';

  @override
  String get availableSources => 'Mevcut Kaynaklar';

  @override
  String get seasons => 'Sezonlar';

  @override
  String get episodes => 'Bölümler';

  @override
  String get selectSourceToPlay =>
      'Oynatmak için “Mevcut Kaynaklar” bölümünden bir kaynak seçin.';

  @override
  String episodeCountOnly(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString Bölüm',
      one: '1 Bölüm',
    );
    return '$_temp0';
  }

  @override
  String get noEpisodesFound => 'Bölüm bulunamadı';

  @override
  String get local => 'Yerel';

  @override
  String get remote => 'Uzak';

  @override
  String get torrent => 'Torrent';

  @override
  String get unlock => 'Kilidi Aç';

  @override
  String get lock => 'Kilitle';

  @override
  String get sources => 'Kaynaklar';

  @override
  String get tracks => 'İzler';

  @override
  String get content => 'İçerik';

  @override
  String get stats => 'İstatistikler';

  @override
  String get resize => 'Boyutlandır';

  @override
  String get next => 'Sonraki';

  @override
  String get previous => 'Önceki';

  @override
  String get pip => 'PiP';

  @override
  String get rotate => 'Döndür';

  @override
  String get windowed => 'Pencereli';

  @override
  String get fullscreen => 'Tam Ekran';

  @override
  String get movieDetails => 'Film Detayları';

  @override
  String get showDetails => 'Dizi Detayları';

  @override
  String get tagline => 'Slogan';

  @override
  String get status => 'Durum';

  @override
  String get releaseDate => 'Yayın Tarihi';

  @override
  String get firstAirDate => 'İlk Bölüm Tarihi';

  @override
  String get originalLanguage => 'Orijinal Dil';

  @override
  String get originCountry => 'Menşei Ülke';

  @override
  String get budgetLabel => 'Bütçe';

  @override
  String get revenueLabel => 'Hasılat';

  @override
  String get paused => 'Duraklatıldı';

  @override
  String get watched => 'İzlendi';

  @override
  String get watching => 'İzleniyor';

  @override
  String get lastWatched => 'Son İzlenen';

  @override
  String get movie => 'Film';

  @override
  String get director => 'Yönetmen';

  @override
  String get creator => 'Yaratıcı';

  @override
  String get showMore => 'Devamını oku';

  @override
  String get showLess => 'Daha Az';

  @override
  String get viewAll => 'Tümünü Gör';

  @override
  String get serverError => 'Sunucu hatası. Lütfen daha sonra tekrar deneyin.';

  @override
  String get generalError => 'Bir şeyler yanlış gitti. Lütfen tekrar deneyin.';

  @override
  String get skip => 'Atla';

  @override
  String get skipIntro => 'Girişi atla';

  @override
  String get skipOutro => 'Kapanışı atla';

  @override
  String get skipRecap => 'Özeti atla';

  @override
  String get goLive => 'Canlıya Geç';

  @override
  String get dismiss => 'Kapat';

  @override
  String get trying => 'Deneniyor';

  @override
  String get failed => 'Başarısız';

  @override
  String get selected => 'Seçildi';

  @override
  String get playing => 'Oynatılıyor';

  @override
  String get pending => 'Bekliyor';

  @override
  String get openSubtitles => 'OpenSubtitles';

  @override
  String get subDl => 'SubDL';

  @override
  String get subSource => 'SubSource';

  @override
  String get unmeteredQualityPreference => 'Wi-Fi ve kablolu ağ kalite tercihi';

  @override
  String get mobileQualityPreference => 'Mobil kalite tercihi';

  @override
  String get anyNoPreference => 'Fark etmez';

  @override
  String get accounts => 'Hesaplar';

  @override
  String get connectionFailed => 'Bağlantı başarısız';

  @override
  String get username => 'Kullanıcı adı';

  @override
  String get password => 'Parola';

  @override
  String get apiKey => 'API anahtarı';

  @override
  String get email => 'E-posta';

  @override
  String get openSubtitlesAuthSubtitle =>
      'Daha yüksek limitler ve reklamsız altyazılar için hesap bilgilerinizi girin.';

  @override
  String get subDlAuthSubtitle =>
      'SubDL API anahtarınızı doğrudan girin veya aşağıdan hesap bilgilerinizle alın.';

  @override
  String get subSourceAuthSubtitle =>
      'SubSource ek ayar gerektirmeden çalışır, ancak daha güvenilir olması için kendi resmî API anahtarınızı ekleyebilirsiniz.';

  @override
  String get qualityNotGuaranteed =>
      'Kalite garanti edilmez. Kaynaklar bu tercihe göre sıralanır; birden fazla kalite sunan bir kaynak bu kalitede ya da altındaki en yakın kalitede oynatılır. Oynatma, sağlayıcının gerçekte ne sunduğuna bağlıdır.';

  @override
  String get keepSourcesOriginalOrder => 'Kaynakları özgün sırasında tut';

  @override
  String get openLink => 'Bağlantıyı aç';

  @override
  String get diagnostics => 'Tanılama';

  @override
  String get viewLogs => 'Günlükleri görüntüle';

  @override
  String get viewLogsSubtitle => 'Uygulama etkinliğini ve hataları görüntüle';

  @override
  String get clearCache => 'Resim ve video önbelleğini temizle';

  @override
  String get clearCacheSubtitle =>
      'Önbellekteki resim ve videoların kapladığı alanı boşaltır';

  @override
  String get clearCacheDialogTitle => 'Önbellek temizlensin mi?';

  @override
  String get clearCacheDialogContent =>
      'Önbellekteki resimler ve video dosyaları silinecek. İndirmeleriniz, ayarlarınız, geçmişiniz ve eklentileriniz kalır.';

  @override
  String get clearCacheNow => 'Önbelleği Temizle';

  @override
  String get cacheCleared => 'Önbellek temizlendi';

  @override
  String get calculating => 'Hesaplanıyor…';

  @override
  String get playerControls => 'Oynatıcı Kontrolleri';

  @override
  String get playerControlsSubtitle =>
      'Oynatıcının kontrol düğmelerini göster veya gizle';

  @override
  String get showPip => 'Pencere içinde pencere düğmesi';

  @override
  String get showResize => 'Boyutlandırma düğmesi';

  @override
  String get showRotate => 'Döndürme düğmesi';

  @override
  String get showPlaybackSpeed => 'Oynatma hızı düğmesi';

  @override
  String get showVolume => 'Ses düğmesi';

  @override
  String get showEpisodeNavigation => 'Önceki / sonraki bölüm düğmeleri';

  @override
  String get playerNothingToPlay => 'Oynatılacak bir şey yok.';

  @override
  String playerCouldNotLoadSources(String error) {
    return 'Kaynaklar yüklenemedi: $error';
  }

  @override
  String get playerResolutionCancelled => 'İptal edildi.';

  @override
  String get playerNoStreamsFound => 'Kaynak bulunamadı.';

  @override
  String get playerDrmWidevine =>
      'Bu kaynak Widevine DRM kullanıyor; bunun için gereken lisans modülü bu oynatıcıda yok.';

  @override
  String get playerDrmPlayReady =>
      'Bu kaynak PlayReady DRM kullanıyor; bunun için gereken lisans modülü bu oynatıcıda yok.';

  @override
  String get playerDrmLicenceServer =>
      'Bu kaynak için lisans sunucusundan bir şifre çözme anahtarı gerekiyor, ancak sunucu kullanılabilir bir anahtar vermedi.';

  @override
  String get playerDrmUnknown =>
      'Bu kaynak şifreli ve kullanılabilir bir şifre çözme anahtarı verilmedi.';

  @override
  String playerPlaybackFailed(String error) {
    return 'Oynatma başarısız: $error';
  }

  @override
  String playerNoSourcesPlayable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count kaynağın hiçbiri oynatılamadı.',
      one: 'Mevcut tek kaynak oynatılamadı.',
    );
    return '$_temp0';
  }

  @override
  String playerNoSourcesPlayableWithReason(int count, String reason) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count kaynağın hiçbiri oynatılamadı – $reason',
      one: 'Mevcut tek kaynak oynatılamadı – $reason',
    );
    return '$_temp0';
  }

  @override
  String get playerPreparingTorrent => 'Torrent hazırlanıyor…';

  @override
  String playerTorrentPeers(
    int connected,
    int total,
    String speed,
    String loaded,
  ) {
    return '$connected/$total eş · $speed · $loaded indirildi';
  }

  @override
  String get playerReasonTorrentNotPrepared => 'torrent hazırlanamadı';

  @override
  String get playerReasonNoPlayableAddress =>
      'kaynağın oynatılabilir bir adresi yok';

  @override
  String get playerReasonLiveFeedDropped => 'canlı yayın tekrar tekrar kesildi';

  @override
  String get playerReasonStreamEndedEarly => 'video çok erken bitti';

  @override
  String get playerReasonPlaybackError => 'oynatma hatası';

  @override
  String get playerReasonSourceStoppedResponding =>
      'kaynak yanıt vermeyi bıraktı';

  @override
  String get playerReasonSourceNeverStarted => 'kaynak hiç başlamadı';

  @override
  String get playerReasonNetworkDropped => 'ağ bağlantısı koptu';

  @override
  String get playerSourceReachable => 'Erişilebilir';

  @override
  String get playerReasonStreamEndedBeforePlaying =>
      'video hiç oynatılmadan bitti';

  @override
  String playerFinished(String title) {
    return '$title bitti';
  }

  @override
  String get playerReconnecting => 'Yeniden bağlanıyor…';

  @override
  String get playerWaitingForNetwork => 'Ağ bekleniyor…';

  @override
  String get torrentStats => 'Torrent istatistikleri';

  @override
  String get original => 'Orijinal';

  @override
  String playerTrackNumber(int id) {
    return 'İz $id';
  }

  @override
  String get subtitleDelay => 'Altyazı gecikmesi';

  @override
  String get playerSourceRestoredPrevious =>
      'O kaynak oynatılamadı. Önceki kaynağa dönüldü.';

  @override
  String get playerTorrentFileNotReady =>
      'Bu dosya henüz oynatılmaya hazır değil.';

  @override
  String get torrentFiles => 'Torrent dosyaları';

  @override
  String get audio => 'Ses';

  @override
  String get noAudioTracksReported => 'Ses rayı bildirilmedi';

  @override
  String get loadSubtitleFile => 'Altyazı dosyası yükle';

  @override
  String get searchSubtitlesOnline => 'İnternette ara';

  @override
  String get subtitleLanguage => 'Altyazı dili';

  @override
  String subtitleSearchFailed(String error) {
    return 'Arama başarısız: $error';
  }

  @override
  String get subtitleSearchPrompt => 'Altyazı bulmak için bir başlık arayın.';

  @override
  String get noSubtitlesFoundTryAnother =>
      'Altyazı bulunamadı. Başka bir başlık veya dil deneyin ya da bağlantınızı kontrol edin.';

  @override
  String get seedsPeers => 'Gönderen / Eş';

  @override
  String get subtitleAppearanceNote =>
      'Değişiklikler hemen görünür. Video oynatılırken bunları oynatıcının Altyazılar sekmesindeki Altyazı stili sayfasından da değiştirebilirsiniz.';

  @override
  String get textSize => 'Metin boyutu';

  @override
  String get subtitleTextColour => 'Metin rengi';

  @override
  String get resetSubtitleAppearance => 'Altyazı görünümünü sıfırla';

  @override
  String get resetSubtitleAppearanceSubtitle =>
      '22 boyutunda beyaz metne döner';

  @override
  String get subtitlePreviewSample =>
      'Pijamalı hasta yağız şoföre çabucak güvendi';

  @override
  String get colorWhite => 'Beyaz';

  @override
  String get colorYellow => 'Sarı';

  @override
  String get colorCyan => 'Camgöbeği';

  @override
  String get colorGreen => 'Yeşil';

  @override
  String get colorMagenta => 'Macenta';

  @override
  String get colorRed => 'Kırmızı';

  @override
  String get colorBlack => 'Siyah';

  @override
  String get colorDarkGrey => 'Koyu gri';

  @override
  String get subtitleStyle => 'Altyazı stili';

  @override
  String get subtitleBackgroundOpacity => 'Arka plan opaklığı';

  @override
  String get subtitleOutline => 'Kenarlık';

  @override
  String get subtitleOutlineNone => 'Yok';

  @override
  String get subtitleOutlineThin => 'İnce';

  @override
  String get subtitleOutlineNormal => 'Normal';

  @override
  String get subtitleOutlineThick => 'Kalın';

  @override
  String get subtitlePosition => 'Konum';

  @override
  String get subtitlePositionBottom => 'Alt';

  @override
  String subtitlePositionRaised(int percent) {
    return '+%$percent';
  }

  @override
  String get subtitleBold => 'Kalın yazı';

  @override
  String get subtitleFont => 'Yazı tipi';

  @override
  String get subtitleFontDefault => 'Varsayılan';

  @override
  String get subtitleFontSerif => 'Tırnaklı (serif)';

  @override
  String get subtitleFontMonospace => 'Eş aralıklı';

  @override
  String get subtitleTextOpacity => 'Metin opaklığı';

  @override
  String subtitlePercent(int percent) {
    return '%$percent';
  }

  @override
  String get subtitleEncoding => 'Kodlama';

  @override
  String get subtitleEncodingAuto => 'Otomatik';

  @override
  String get subtitleEncodingCentralEuropean => 'Orta Avrupa';

  @override
  String get subtitleEncodingCyrillic => 'Kiril';

  @override
  String get subtitleEncodingWestern => 'Batı';

  @override
  String get subtitleEncodingGreek => 'Yunanca';

  @override
  String get subtitleEncodingTurkish => 'Türkçe';

  @override
  String get subtitleEncodingHebrew => 'İbranice';

  @override
  String get subtitleEncodingArabic => 'Arapça';

  @override
  String get subtitleEncodingBaltic => 'Baltık';

  @override
  String get subtitleEncodingVietnamese => 'Vietnamca';

  @override
  String get stepperDecrease => 'Azalt';

  @override
  String get stepperIncrease => 'Artır';

  @override
  String get playerNowPlaying => 'Şu anda oynatılıyor';

  @override
  String get playerQualityFilterDropped =>
      'Kalite tercihinize uyan kaynak yok, bu yüzden tüm kaynaklar listeleniyor.';

  @override
  String playerSeeders(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count gönderen',
      one: '$count gönderen',
    );
    return '$_temp0';
  }

  @override
  String get playerFiles => 'Dosyalar';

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
    return '$count dk';
  }

  @override
  String get audioDelay => 'Ses gecikmesi';

  @override
  String get subtitleSearchTitleFallback =>
      'Bu başlığın kimliğiyle eşleşen sonuç yok. Bunun yerine adıyla eşleşenler gösteriliyor.';

  @override
  String get subtitleSearchSeasonFallback =>
      'Bu bölüm için altyazı yok. Bunlar tüm sezon için; dosya adındaki bölüm numarasını kontrol edin.';

  @override
  String get sourcesSearching => 'Scraper\'larda aranıyor…';

  @override
  String get sourcesEmptyFiltered => 'Geçerli filtrelerle eşleşen kaynak yok.';

  @override
  String get sourcesEmptyAllFailed =>
      'Tüm scraper\'lar başarısız oldu. Bağlantınızı kontrol edin veya scraper\'ları güncelleyin.';

  @override
  String sourcesEmptySomeFailed(int failed, int total) {
    return 'Kaynak bulunamadı. $total scraper\'dan $failed tanesi başarısız oldu.';
  }

  @override
  String get sourcesEmptyNothingFound =>
      'Scraper\'larınızın hiçbirinde bu başlık yok.';

  @override
  String get subtitleDefault => 'Varsayılan altyazı';

  @override
  String get subtitleDefaultAuto => 'Otomatik';

  @override
  String get subtitleDefaultAutoDetail =>
      'Video, kaynağının seçtiği altyazıyla başlar; kaynakta varsa altyazı diliniz tercih edilir.';

  @override
  String get subtitleDefaultOffDetail =>
      'Video altyazısız başlar. Oynatıcıdaki Altyazılar menüsünden yine de açabilirsiniz.';

  @override
  String get audioLanguage => 'Ses dili';

  @override
  String get audioLanguageAuto => 'Otomatik';

  @override
  String get audioLanguageAutoDetail =>
      'Video, kaynağının seçtiği sesle başlar.';

  @override
  String get networkBuffer => 'Ağ arabelleği';

  @override
  String playerGettingLinks(String plugin) {
    return '$plugin: kaynaklar alınıyor…';
  }

  @override
  String get playerSourceChecking => 'Kontrol ediliyor…';

  @override
  String get playerSourceOpening => 'Açılıyor…';

  @override
  String get playerSourceNotChecked => 'Kontrol edilmedi';

  @override
  String get playerReasonNoAnswer => 'bağlantıdan yanıt yok';

  @override
  String get playerSourceUnplayable => 'Oynatılamıyor';

  @override
  String get playerSourceCannotSeek => 'İleri sarılamaz';

  @override
  String get playerSourceNotVideo => 'Video değil';

  @override
  String get nuvioPlugins => 'Nuvio Eklentileri';

  @override
  String get stremioAddons => 'Stremio Eklentileri';

  @override
  String get addonSourcesSearchTooltip => 'Kaynaklarda ara';

  @override
  String get addonSourcesCloseSearchTooltip => 'Aramayı kapat';

  @override
  String get addonSourcesSearchHint => 'Eklenti, sağlayıcı, kalite…';

  @override
  String get cloudStream => 'CloudStream';

  @override
  String get searchTagSkyStream => 'SkyStream';

  @override
  String get searchTagStremio => 'Stremio';

  @override
  String get searchTagNuvio => 'Nuvio';

  @override
  String get cloudStreamExtensions => 'CloudStream Eklentileri';

  @override
  String get cloudStreamExtensionsSubtitle =>
      'CloudStream (.cs3) eklentilerini kur ve yönet';

  @override
  String get cloudStreamOn =>
      'Kurulu eklentilerin sağlayıcıları Ana Sayfa\'da, aramada ve sağlayıcı listesinde görünür.';

  @override
  String get cloudStreamOff =>
      'Kapalı: Hiçbir CloudStream eklentisi yüklenmez, sağlayıcıları her yerde gizlenir. Hiçbir şey kaldırılmaz.';

  @override
  String cloudStreamUpdatesAvailable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count güncelleme mevcut',
      one: '$count güncelleme mevcut',
    );
    return '$_temp0';
  }

  @override
  String get cloudStreamRemove => 'Kaldır';

  @override
  String cloudStreamProviders(String names) {
    return 'Sağlayıcılar: $names';
  }

  @override
  String get cloudStreamUpdate => 'Güncelle';

  @override
  String cloudStreamUninstalled(String name) {
    return '$name kaldırıldı';
  }

  @override
  String get clearanceVerify => 'Doğrula';

  @override
  String checksCheckingAll(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count site otomatik doğrulanıyor…',
      one: '$count site otomatik doğrulanıyor…',
    );
    return '$_temp0';
  }

  @override
  String checksNeedYou(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count site sizi bekliyor',
      one: '$count site sizi bekliyor',
    );
    return '$_temp0';
  }

  @override
  String checksCleared(int count) {
    return '$count doğrulandı';
  }

  @override
  String checksChecking(int count) {
    return '$count doğrulanıyor';
  }

  @override
  String checksFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count doğrulanamadı',
      one: '$count doğrulanamadı',
    );
    return '$_temp0';
  }

  @override
  String checksOpening(String site) {
    return '$site doğrulaması açılıyor…';
  }

  @override
  String get checksVerifyAll => 'Tümünü doğrula';

  @override
  String get checksShow => 'Siteleri göster';

  @override
  String get checksHide => 'Siteleri gizle';

  @override
  String get checkStateNeedsYou => 'Sizden kısa bir doğrulama bekliyor';

  @override
  String get checkStateCleared => 'Doğrulandı';

  @override
  String get checkStateSearchingAgain => 'Doğrulandı · yeniden aranıyor…';

  @override
  String get checkStateUnreachable => 'Siteye ulaşılamadı';

  @override
  String get checkStateBlocked => 'Site engelledi; VPN olmadan deneyin';

  @override
  String checkStateSentElsewhere(String host) {
    return 'Tarayıcıyı $host adresine yönlendiriyor; eklentinin güncellenmesi gerekebilir';
  }

  @override
  String get checkStateStillNotCleared => 'Hâlâ doğrulanmadı';

  @override
  String get checkStateOutdated =>
      'Bu sitenin doğrulamasını geçmek için Android System WebView uygulamasını güncelleyin';

  @override
  String get checkStateTooOld =>
      'Bu cihazın tarayıcısı bu sitenin doğrulaması için çok eski';

  @override
  String get checkStateIneffective =>
      'Doğrulama geçildi, ancak bu site SkyStream\'i hâlâ reddediyor. Birkaç dakika sonra tekrar deneyin.';

  @override
  String get checkStateKeepsAsking =>
      'Bu site sürekli doğrulama istiyor. Daha sonra veya VPN olmadan deneyin.';

  @override
  String get checkUpdateWebView => 'Güncelle';

  @override
  String get checkAskAgain => 'Yeniden sor';

  @override
  String get checkQuietNote => 'Kendiliğinden açılmaz';

  @override
  String checkMovedFrom(String site) {
    return 'eski adresi: $site';
  }

  @override
  String get checkCloudStreamExtension => 'Bir CloudStream eklentisi';

  @override
  String checkLineChecking(String site, int seconds) {
    return '$site otomatik doğrulanıyor… $seconds sn';
  }

  @override
  String checkLineNeedsYou(String site) {
    return '$site kısa bir doğrulama istiyor';
  }

  @override
  String get extensionSheetCantShow =>
      'Bu kısım henüz SkyStream\'de gösterilemiyor.';

  @override
  String get extensionSheetClose => 'Kapat';

  @override
  String get extensionSheetForceClose => 'Zorla kapat';

  @override
  String get extensionSheetMore => 'Daha fazla';

  @override
  String extensionSheetError(String error) {
    return 'Eklenti bunu kabul etmedi: $error';
  }

  @override
  String get extensionSheetFieldHint => 'Buraya yazın';

  @override
  String get extensionCopied => 'Kopyalandı';

  @override
  String get extensionOpenLink => 'Bağlantıyı aç';

  @override
  String get swipeAgainToBoost =>
      '%100 sınırını geçmek için yeniden yukarı kaydırın';

  @override
  String get showStatusOngoing => 'Devam ediyor';

  @override
  String get showStatusCompleted => 'Tamamlandı';

  @override
  String get comingSoon => 'Yakında';

  @override
  String episodeAirsOn(String date) {
    return '$date tarihinde yayında';
  }

  @override
  String seasonNumberAndName(Object number, String name) {
    return 'Sezon $number: $name';
  }

  @override
  String castLine(String names) {
    return 'Oyuncular: $names';
  }

  @override
  String get actorRoleMain => 'Başrol';

  @override
  String get actorRoleSupporting => 'Yardımcı rol';

  @override
  String get actorRoleBackground => 'Figüran';

  @override
  String get playerQuality => 'Kalite';

  @override
  String get playerQualityAuto => 'Otomatik';

  @override
  String playerQualityAutoPlaying(String height) {
    return 'Otomatik · $height';
  }

  @override
  String get networkBufferAuto => 'Otomatik (önerilen)';

  @override
  String get networkBufferAutoHint =>
      'Her video için bit hızına ve bu cihazın belleğine göre boyutlandırılır.';

  @override
  String get devQoeLog => 'QoE günlüğü';

  @override
  String get devQoeLogSubtitle =>
      'Oynatma zamanlamalarını uygulama günlüğüne yazar';

  @override
  String get playerGoLive => 'Canlıya git';

  @override
  String playerBehindLive(String time) {
    return 'Canlıdan $time geride';
  }

  @override
  String devDisplayReadout(int width, int height, String ratio) {
    return 'Ekran: $width × $height dp, $ratio×';
  }

  @override
  String get windowMinimize => 'Simge durumuna küçült';

  @override
  String get windowMaximize => 'Ekranı kapla';

  @override
  String get windowRestore => 'Önceki boyuta getir';

  @override
  String get windowStayOnTop => 'Üstte tut';

  @override
  String get menuWindow => 'Pencere';

  @override
  String get menuStayOnTop => 'Üstte Tut';

  @override
  String get menuDisableStayOnTop => 'Üstte Tutmayı Bırak';

  @override
  String get migrationTitle => 'Kütüphaneniz güncelleniyor';

  @override
  String get migrationBody =>
      'Bu, güncellemeden sonra bir kez yapılır. Geçmişiniz, yer imleriniz, indirmeleriniz ve ayarlarınız yeni sürüme taşınır.';

  @override
  String migrationProgress(int step, int steps) {
    return 'Adım $step / $steps';
  }

  @override
  String get migrationStalled =>
      'Kütüphanenizin güncellenmesi son iki seferde tamamlanamadı.';

  @override
  String get storageNewerTitle =>
      'Bu kütüphane, SkyStream\'in daha yeni bir sürümüne ait';

  @override
  String get storageNewerBody =>
      'Açmak için en son SkyStream sürümünü kurun. Bu cihazda hiçbir şey değiştirilmedi.';

  @override
  String get safeStartNotice =>
      'SkyStream, iki başarısız başlatmadan sonra eklentiler olmadan başlatıldı.';

  @override
  String get extensionsOffThisLaunch =>
      'Uygulama düzgün başlamadığı için eklentiler bu açılışta kapalı. Bir sonraki açılışta yeniden yüklenir.';

  @override
  String get checkForUpdates => 'Güncellemeleri kontrol et';

  @override
  String get addAddon => 'Eklenti ekle';

  @override
  String get switchOn => 'Etkinleştir';

  @override
  String get switchOff => 'Devre dışı bırak';

  @override
  String get catalogLastCheckFailed => 'Son kontrol başarısız oldu';

  @override
  String get catalogErrorNotARepository => 'Bu adres bir depo değil';

  @override
  String get catalogErrorUnreachable => 'Ulaşılamadı';

  @override
  String get catalogErrorNeedsPerson =>
      'Sitesi doğrulama istiyor: Siteyi açıp doğrulamayı geçin';

  @override
  String get catalogErrorTooLarge => 'Yüklenemeyecek kadar büyük';

  @override
  String get catalogErrorBadArchive =>
      'İndirilen dosya kullanılabilir bir eklenti değil';

  @override
  String get catalogErrorIncompatible => 'Uygulamanın bu sürümüyle çalışmıyor';

  @override
  String get catalogErrorAlreadyAdded => 'Zaten eklenmiş';

  @override
  String get catalogErrorSystemOff => 'Önce CloudStream\'i etkinleştirin';

  @override
  String get catalogErrorNotListed => 'Deposu artık bunu listelemiyor';

  @override
  String get catalogErrorNameClash =>
      'Scraper\'larından ikisinin dosya adı aynı';

  @override
  String get catalogErrorUnexpected => 'Bir şeyler yanlış gitti';

  @override
  String get repositoryGeneric => 'Depo';

  @override
  String get addonGeneric => 'Eklenti';

  @override
  String extensionsNewRepositoriesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count yeni depo',
      one: '$count yeni depo',
    );
    return '$_temp0';
  }

  @override
  String get searchNoExtensions => 'Arama yapmak için eklenti ekleyin';

  @override
  String get searchSectionLoadFailed => 'Yüklenemedi';

  @override
  String get extensionFailedTimeout => 'Yanıt vermesi çok uzun sürdü';

  @override
  String get extensionFailedCheck => 'Sitesi doğrulama istiyor';

  @override
  String get extensionFailedOffline => 'Bağlanılamadı';

  @override
  String get extensionCutShort => 'Yanıt vermeden durdu';

  @override
  String get titleMissing => 'Bu başlığın eklentisi kurulu değil veya kapalı';

  @override
  String get titleExtensionFailed => 'Eklentisi yüklenemedi';

  @override
  String get titleWaiting => 'Eklentisinin yüklenmesi bekleniyor';

  @override
  String get titleNotDescribed =>
      'Hiçbir eklenti bu başlığın detaylarını veremedi';

  @override
  String get noStreamsFound => 'Kaynak bulunamadı';

  @override
  String get checkingDebrid => 'Debrid kontrol ediliyor…';

  @override
  String get titleNeedsTmdbKey => 'Bu başlık için TMDB anahtarı gerekiyor';

  @override
  String get titleTmdbKeyRefused => 'TMDB, anahtarı reddetti';

  @override
  String get titleNoDetails => 'Bu başlık için detay yok';

  @override
  String get titleNotLinked =>
      'Bu anime TMDB ile eşleştirilmemiş, bu yüzden kaynak bulunamıyor';

  @override
  String get gridEmpty => 'Burada gösterilecek bir şey yok';

  @override
  String get gridLoadFailed => 'Bu liste yüklenemedi';

  @override
  String get gridMoreFailed => 'Devamı yüklenemedi';

  @override
  String get gridUnavailable => 'Bu liste kullanılamıyor';

  @override
  String get chooseProvider => 'Sağlayıcı seç';

  @override
  String get homeFirstRunTitle =>
      'İzlemeye başlamak için bir sağlayıcı ekleyin';

  @override
  String get homeFirstRunBody =>
      'SkyStream hiçbir içerik barındırmaz. İçerikler, eklediğiniz depolardaki sağlayıcılardan gelir.';

  @override
  String get homeStepAddRepository => 'Bir depo ekleyin';

  @override
  String get homeStepInstallProvider => 'Bir sağlayıcı kurun';

  @override
  String get homeSelectBody =>
      'Ana Sayfa\'yı doldurmak için bir sağlayıcı seçin veya Eklentiler\'den bir tane kurun.';

  @override
  String get homeNothingTitle => 'Ana Sayfa\'da bir şey yok';

  @override
  String get homeNothingBody =>
      'Burada hiçbir sağlayıcı gösterilmiyor. Birini seçin veya Keşfet\'te bir şeyler bulun.';

  @override
  String get exploreTitles => 'Başlıkları keşfet';

  @override
  String homeUnavailableTitle(String provider) {
    return '$provider kullanılamıyor';
  }

  @override
  String get homeUnavailableBody =>
      'Kaldırılmış, kapatılmış veya yüklenememiş olabilir. Ana Sayfa\'da seçili kalır.';

  @override
  String homeLoadFailedTitle(String provider) {
    return '$provider yüklenemedi';
  }

  @override
  String get youreOffline => 'Çevrimdışısınız';

  @override
  String get wifiSignInTitle => 'Bu Wi-Fi ağında oturum açmanız gerekiyor';

  @override
  String get wifiSignInBody => 'Oturum açana kadar hiçbir şey yüklenmez.';

  @override
  String get wifiSignInOpen => 'Wi-Fi\'de oturum aç';

  @override
  String get wifiSignInNotOpened =>
      'Oturum açma sayfası açılamadı. Cihazınızın Wi-Fi ayarlarını açın.';

  @override
  String homeProviderEmpty(String provider) {
    return '$provider: gösterilecek bir şey yok';
  }

  @override
  String get homeOfflineSaved => 'Çevrimdışı · önceki başlıklar gösteriliyor';

  @override
  String get homeUpdateFailedSaved =>
      'Güncellenemedi · önceki başlıklar gösteriliyor';

  @override
  String get homeOneProviderAtATime =>
      'Ana Sayfa aynı anda tek bir sağlayıcı gösterir';

  @override
  String get homeShowNothing => 'Ana Sayfa\'da hiçbir şey gösterme';

  @override
  String get searchProviders => 'Sağlayıcı ara';

  @override
  String get addToBookmarks => 'Yer imlerine ekle';

  @override
  String get removeFromBookmarks => 'Yer imlerinden kaldır';

  @override
  String get bookmarkAddFailed => 'Yer imlerine eklenemedi';

  @override
  String get moreOptions => 'Diğer seçenekler';

  @override
  String get keyHintEnter => 'Enter';

  @override
  String get keyHintDelete => 'Del';

  @override
  String homeSlidePosition(int number, int count) {
    return '$number / $count';
  }

  @override
  String get homePauseSlideshow => 'Slayt gösterisini duraklat';

  @override
  String get homePlaySlideshow => 'Slayt gösterisini oynat';

  @override
  String get homeMoreInfo => 'Daha fazla bilgi';

  @override
  String get viewDetailsAction => 'Detayları görüntüle';

  @override
  String get clearWatchHistoryTitle => 'İzleme geçmişi temizlensin mi?';

  @override
  String get clearWatchHistoryBody =>
      'İzlediğiniz her şey Geçmiş ve İzlemeye Devam Et listelerinden kaldırılır. Yer imleri ve indirmeler kalır.';

  @override
  String homeMinutesLeft(int minutes) {
    return '$minutes dk kaldı';
  }

  @override
  String get homeLiveChannel => 'Canlı kanal';

  @override
  String get removeFromHistoryAction => 'Geçmişten kaldır';

  @override
  String get removeFromTraktAction => 'Trakt\'tan kaldır';

  @override
  String get syncedFromTrakt => 'Trakt\'tan eşitlenenler';

  @override
  String removeFromTraktTitle(String title) {
    return '$title Trakt\'tan kaldırılsın mı?';
  }

  @override
  String get removeFromTraktBody =>
      'İzleme ilerlemesi Trakt hesabınızdan ve bu hesapla eşitlenen tüm cihazlardan kaldırılır. Bu cihazdaki geçmişiniz kalır.';

  @override
  String get syncedRemoveFailed => 'Trakt\'tan kaldırılamadı';

  @override
  String searchResultsFor(String query) {
    return '“$query” için sonuçlar';
  }

  @override
  String get searchScopeAll => 'Tüm sağlayıcılar';

  @override
  String searchOnlyProvider(String provider) {
    return 'Yalnızca $provider';
  }

  @override
  String get searchClearQuery => 'Aramayı temizle';

  @override
  String get searchChipPending => '…';

  @override
  String get searchChipNone => '· yok';

  @override
  String get searchChipFailed => 'başarısız';

  @override
  String get searchChipFailedRetry => 'başarısız · Yeniden Dene';

  @override
  String searchChipCutShortRetry(int count) {
    return '$count · Yeniden Dene';
  }

  @override
  String searchChipLabelResults(String provider, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sonuç',
      one: '$count sonuç',
    );
    return '$provider, $_temp0';
  }

  @override
  String searchChipLabelSearching(String provider) {
    return '$provider, aranıyor';
  }

  @override
  String searchChipLabelNone(String provider) {
    return '$provider, sonuç yok';
  }

  @override
  String searchChipLabelFailed(String provider) {
    return '$provider, arama yapılamadı';
  }

  @override
  String searchChipLabelFailedRetry(String provider) {
    return '$provider, arama yapılamadı. Yeniden Dene';
  }

  @override
  String searchChipLabelCutShortRetry(String provider, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sonuç',
      one: '$count sonuç',
    );
    return '$provider, şimdilik $_temp0. Yeniden Dene';
  }

  @override
  String searchSectionResults(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sonuç',
      one: '$count sonuç',
    );
    return '$_temp0';
  }

  @override
  String get searchTypeLive => 'Canlı';

  @override
  String searchHitCaption(String type, String year) {
    return '$type · $year';
  }

  @override
  String get searchIdleTitle => 'Sağlayıcılarınızda arayın';

  @override
  String searchNoResultsFor(String query) {
    return '“$query” için sonuç yok';
  }

  @override
  String get searchAllProviders => 'Tüm sağlayıcılarda ara';

  @override
  String get searchFailedTitle => 'Arama yapılamadı';

  @override
  String get searchSuggestions => 'ÖNERİLER';

  @override
  String get searchClearRecents => 'Temizle';

  @override
  String get searchClearRecentsTitle => 'Son aramalar temizlensin mi?';

  @override
  String get searchClearRecentsBody =>
      'Hem Ara\'dan hem de Keşfet\'teki aramadan temizlenir.';

  @override
  String searchFillSuggestion(String title) {
    return '$title başlığını arama alanına yaz';
  }

  @override
  String get clearRecentSearches => 'Son aramaları temizle';

  @override
  String get searchBackClears => 'Geri tuşu aramayı temizler';

  @override
  String get letterGridSpace => 'Boşluk';

  @override
  String get letterGridBackspace => 'Geri sil';

  @override
  String get letterGridKeyboard => 'Sistem klavyesi';

  @override
  String get exploreFilters => 'Filtreler';

  @override
  String exploreFiltersActive(int count) {
    return 'Filtreler, $count etkin';
  }

  @override
  String get exploreGenre => 'Tür';

  @override
  String get exploreYear => 'Yıl';

  @override
  String get exploreRating => 'Puan';

  @override
  String get exploreTitleLanguage => 'Başlık dili';

  @override
  String get exploreAnyGenre => 'Tüm türler';

  @override
  String get exploreAnyYear => 'Tüm yıllar';

  @override
  String get exploreAnyRating => 'Tüm puanlar';

  @override
  String exploreRatingAtLeast(int rating) {
    return '$rating+ yıldız';
  }

  @override
  String exploreLanguageChip(String language) {
    return 'Dil: $language';
  }

  @override
  String exploreTitleLanguageChip(String language) {
    return 'Başlık dili: $language';
  }

  @override
  String get exploreClear => 'Temizle';

  @override
  String get exploreDone => 'Bitti';

  @override
  String get exploreRemoveFilter => 'Filtreyi kaldır';

  @override
  String get exploreTitleRomaji => 'Romaji';

  @override
  String get exploreTitleNative => 'Orijinal';

  @override
  String get exploreTrendingTvShows => 'Trend Diziler';

  @override
  String get exploreAiringToday => 'Bugün Yayınlananlar';

  @override
  String get exploreAnimeTrending => 'Şu anda trend olanlar';

  @override
  String get exploreAnimeAiredRecently => 'Yayına yeni girenler';

  @override
  String get exploreAnimeTopSeason => 'Sezonun en iyileri';

  @override
  String get exploreAnimeBestLastSeason => 'Geçen sezonun en iyileri';

  @override
  String get exploreNeedsTmdbKey =>
      'Keşfet sayfası için TMDB anahtarı gerekiyor';

  @override
  String get exploreNeedsTmdbKeyHint =>
      'Filmler ve diziler TMDB\'den gelir. Anime ve Stremio için anahtar gerekmez.';

  @override
  String get exploreRowFailed => 'Bu liste yüklenemedi';

  @override
  String get exploreLoadFailed => 'Keşfet sayfası yüklenemedi';

  @override
  String exploreRated(String score) {
    return '★ $score';
  }

  @override
  String get titleTmdbUnreachable =>
      'TMDB\'ye ulaşılamadı, bu yüzden kaynak bulunamıyor';

  @override
  String get sourcesCached => 'Önbellekte';

  @override
  String get sourcesOpensApp => 'Başka uygulama';

  @override
  String get libraryHistory => 'Geçmiş';

  @override
  String get libraryNoDownloadsHint =>
      'İndirdiğiniz filmler ve bölümler burada, çevrimdışıyken bile oynatılır.';

  @override
  String get libraryNoBookmarks => 'Henüz yer imi yok';

  @override
  String get libraryNoBookmarksHint =>
      'Bir başlığı detay sayfasından yer imlerine ekleyin, burada görünsün.';

  @override
  String get libraryNoHistory => 'Burada henüz bir şey yok';

  @override
  String get libraryNoHistoryHint => 'İzledikleriniz burada görünür.';

  @override
  String get libraryDownloadsFailed => 'İndirmeleriniz yüklenemedi';

  @override
  String get libraryBookmarksFailed => 'Yer imleriniz yüklenemedi';

  @override
  String get libraryHistoryFailed => 'Geçmişiniz yüklenemedi';

  @override
  String get bookmark => 'Yer imi';

  @override
  String get settingsFullScreenLine =>
      'Uygulama ekranı kaplar, oynatıcı da TV düzenini kullanır. Televizyona bağlı bir bilgisayar içindir.';

  @override
  String get settingsGeneralLine => 'Dil, başlangıç sekmesi, izleme geçmişi';

  @override
  String get settingsSystemDefault => 'Sistem varsayılanı';

  @override
  String get settingsWatchHistoryOn =>
      '“İzlemeye Devam Et” listesini oluşturur';

  @override
  String get searchChipSiteCheck => 'doğrulama';

  @override
  String searchChipLabelSiteCheck(String provider) {
    return '$provider, site doğrulaması bekleniyor';
  }

  @override
  String get searchCheckStateChecking => 'Otomatik doğrulanıyor…';

  @override
  String get searchCheckStateOpening => 'Doğrulama açılıyor…';

  @override
  String get sourcesOpen => 'Aç';

  @override
  String get sourcesPeerToPeer => 'P2P';

  @override
  String extensionFailedBlocked(String host) {
    return '$host bu bağlantıyı engelledi; VPN olmadan deneyin';
  }

  @override
  String extensionFailedHttp(String host, String status) {
    return '$host $status hatasıyla yanıt verdi';
  }

  @override
  String get extensionNotHandled => 'Bu tür başlıkları desteklemiyor';

  @override
  String sourcesOfSystem(String system) {
    return '$system Kaynakları';
  }

  @override
  String get sourcesAsking => 'Eklentilerde aranıyor…';

  @override
  String get sourcesSearchingLinks => 'Kaynaklar aranıyor…';

  @override
  String sourcesFromAddons(int links, int addons) {
    String _temp0 = intl.Intl.pluralLogic(
      addons,
      locale: localeName,
      other: '$addons eklentiden',
      one: '$addons eklentiden',
    );
    String _temp1 = intl.Intl.pluralLogic(
      links,
      locale: localeName,
      other: '$links kaynak',
      one: '$links kaynak',
    );
    return '$_temp0 $_temp1';
  }

  @override
  String sourcesFound(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count kaynak bulundu',
      one: '$count kaynak bulundu',
    );
    return '$_temp0';
  }

  @override
  String sourcesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count kaynak',
      one: '$count kaynak',
    );
    return '$_temp0';
  }

  @override
  String sourcesCountUnavailable(int count, int unavailable) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count kaynak',
      one: '$count kaynak',
    );
    return '$_temp0, $unavailable tanesi kullanılamıyor';
  }

  @override
  String sourcesWorking(int count) {
    return '$count çalışıyor';
  }

  @override
  String sourcesWorkingUnavailable(int working, int unavailable) {
    return '$working çalışıyor, $unavailable kullanılamıyor';
  }

  @override
  String sourcesUnavailable(int count) {
    return '$count kaynak kullanılamıyor';
  }

  @override
  String get sourcesTopPick => 'En uygun';

  @override
  String sourcesReady(int count) {
    return 'Oynatmaya hazır ($count)';
  }

  @override
  String get sourcesTested => 'Çalışıyor';

  @override
  String get sourcesDirect => 'Doğrudan';

  @override
  String get sourcesNoneForTitle => 'Bu başlık için kaynak yok';

  @override
  String get sourcesWaiting => 'Bekleniyor…';

  @override
  String sourcesBlocked(int status) {
    return 'Engellendi ($status)';
  }

  @override
  String sourcesNotFound(int status) {
    return 'Bulunamadı ($status)';
  }

  @override
  String get sourcesUnreachable => 'Ulaşılamıyor';

  @override
  String get sourcesTimedOut => 'Zaman aşımı';

  @override
  String get sourcesClearFilters => 'Filtreleri temizle';

  @override
  String get sourcesEmptyNoneOn =>
      'Kaynak bulan bir Stremio eklentisi veya scraper etkin değil. Eklentiler\'den ekleyin.';

  @override
  String get sourcesEmptyNoId =>
      'Bu başlığın TMDB veya IMDb kimliği yok, bu yüzden kaynak bulunamıyor';

  @override
  String get sourcesEmptyNotHandledAddons =>
      'Eklentilerinizin hiçbirinde bu tür başlıklar için kaynak yok.';

  @override
  String get sourcesEmptyNotHandledScrapers =>
      'Scraper\'larınızın hiçbirinde bu tür başlıklar için kaynak yok.';

  @override
  String get sourcesEmptyNotHandledBoth =>
      'Eklentilerinizin ve scraper\'larınızın hiçbirinde bu tür başlıklar için kaynak yok.';

  @override
  String get sourcesEmptyNothingFoundAddons =>
      'Hiçbir eklenti bu başlık için kaynak bulamadı.';

  @override
  String get sourcesEmptyNothingFoundBoth =>
      'Hiçbir eklenti veya scraper bu başlık için kaynak bulamadı.';

  @override
  String get sourcesEmptyAllFailedAddons =>
      'Tüm eklentiler başarısız oldu. Bağlantınızı kontrol edin veya eklentilerinizi güncelleyin.';

  @override
  String get sourcesEmptyAllFailedBoth =>
      'Tüm eklentiler ve scraper\'lar başarısız oldu. Bağlantınızı kontrol edin veya eklentilerinizi güncelleyin.';

  @override
  String sourcesEmptySomeFailedAddons(int failed, int total) {
    return 'Kaynak bulunamadı. $total eklentiden $failed tanesi başarısız oldu.';
  }

  @override
  String sourcesEmptySomeFailedBoth(int failed, int total) {
    return 'Kaynak bulunamadı. $total eklenti ve scraper\'dan $failed tanesi başarısız oldu.';
  }

  @override
  String get bookmarkRemoved => 'Yer imlerinden kaldırıldı';

  @override
  String get libraryUndo => 'Geri al';

  @override
  String get libraryCantOpen => 'Bu başlık buradan açılamıyor.';

  @override
  String get libraryRemoveFailed => 'Kaldırılamadı. Tekrar deneyin.';

  @override
  String get libraryStillLoading =>
      'Eklentiler hâlâ yükleniyor. Birazdan tekrar deneyin.';

  @override
  String get historyTitle => 'İzleme geçmişi';

  @override
  String get historyOff =>
      'İzleme geçmişi kapalı, bu yüzden yeni bir şey eklenmiyor.';

  @override
  String get libraryDownloadQueue => 'İndirme kuyruğu';

  @override
  String get libraryInProgress => 'Devam edenler';

  @override
  String libraryCountDownloading(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString indiriliyor';
  }

  @override
  String libraryCountQueued(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString sırada';
  }

  @override
  String libraryCountWaiting(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString bekliyor';
  }

  @override
  String libraryCountPaused(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString duraklatıldı';
  }

  @override
  String libraryCountFailed(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString başarısız';
  }

  @override
  String libraryCountDone(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString tamamlandı';
  }

  @override
  String get libraryStatusQueued => 'Sırada';

  @override
  String get libraryStatusStarting => 'Başlatılıyor';

  @override
  String get libraryStatusWaiting => 'Bekliyor';

  @override
  String get libraryReasonNoSpace => 'Yeterli yer yok';

  @override
  String get libraryReasonConnection => 'Ağ bağlantısı kesildi';

  @override
  String get libraryReasonNoAccess => 'Klasöre erişim yok';

  @override
  String get libraryReasonLink => 'İndirme bağlantısı artık çalışmıyor';

  @override
  String get libraryReasonNoLink => 'Kaynak bulunamadı';

  @override
  String get libraryFindsLink => 'Yeni bir indirme bağlantısı aranıyor';

  @override
  String get libraryReasonUnsupported => 'Bu tür kaydedilemiyor';

  @override
  String get libraryFileGone => 'Dosya bulunamadı. Taşınmış veya silinmiş.';

  @override
  String get libraryFileOutOfReach =>
      'Klasörüne ulaşılamıyor. Kart veya sürücü bağlı mı?';

  @override
  String libraryEpisodeNamed(String number, String name) {
    return '$number: $name';
  }

  @override
  String get libraryShowEpisodes => 'Bölümleri göster';

  @override
  String get libraryHideEpisodes => 'Bölümleri gizle';

  @override
  String libraryArrived(String received, String total) {
    return '$received / $total';
  }

  @override
  String libraryArrivedAbout(String received, String total) {
    return '$received / yaklaşık $total';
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
    return 'Yaklaşık $size';
  }

  @override
  String get settingsGroupPreferences => 'Tercihler';

  @override
  String get settingsGroupApp => 'Uygulama';

  @override
  String get settingsSkystreamLine => 'Depolar ve eklentileri';

  @override
  String get settingsNuvioLine => 'Kaynak bulan scraper\'lar';

  @override
  String get settingsStremioLine => 'Kataloglar, kaynaklar ve altyazılar';

  @override
  String get settingsAppLine => 'Geliştirici seçenekleri';

  @override
  String get settingsAboutLine => 'Geliştirici, topluluk, sürüm';

  @override
  String get settingsNotSaved =>
      'Bu kaydedilemedi. Uygulamayı kapatana kadar geçerli olur.';

  @override
  String get settingsSkystream => 'SkyStream Sağlayıcıları';

  @override
  String get settingsApp => 'Veri ve Geliştirici';

  @override
  String sourceNumber(int number) {
    return 'Kaynak $number';
  }

  @override
  String get librarySelect => 'Seç';

  @override
  String librarySelectedCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString seçildi';
  }

  @override
  String librarySelectedOf(int selected, int count) {
    final intl.NumberFormat selectedNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String selectedString = selectedNumberFormat.format(selected);
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString bölümden $selectedString tanesi seçildi';
  }

  @override
  String get librarySelectAll => 'Tümünü seç';

  @override
  String get libraryDeselectAll => 'Seçimleri kaldır';

  @override
  String get libraryCancelSelection => 'Seçimi iptal et';

  @override
  String get librarySelectDone => 'Bitti';

  @override
  String get libraryDeleteSelected => 'Seçilenleri sil';

  @override
  String libraryDeleteCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Sil ($countString)';
  }

  @override
  String get libraryDeleteOne => 'Bu indirme silinsin mi?';

  @override
  String libraryDeleteEpisodes(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString bölüm silinsin mi?',
      one: '$countString bölüm silinsin mi?',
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
      other: '$countString indirme silinsin mi?',
      one: '$countString indirme silinsin mi?',
    );
    return '$_temp0';
  }

  @override
  String libraryDeleteOneBody(String name) {
    return '$name bu cihazdan silinecek.';
  }

  @override
  String libraryDeleteManyBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Hepsi bu cihazdan silinecek.',
      one: 'Bu cihazdan silinecek.',
    );
    return '$_temp0';
  }

  @override
  String libraryDeleteFrees(String size) {
    return '$size yer açılacak.';
  }

  @override
  String libraryDeletePartBody(String name) {
    return '$name için indirilen kısım silinecek.';
  }

  @override
  String libraryDeletePartsBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'İndirilen kısımları silinecek.',
      one: 'İndirilen kısmı silinecek.',
    );
    return '$_temp0';
  }

  @override
  String get libraryRemoveQuestion => 'Listeden kaldırılsın mı?';

  @override
  String libraryRemoveGone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Dosyaları artık yerinde değil.',
      one: 'Dosyası artık yerinde değil.',
    );
    return '$_temp0';
  }

  @override
  String libraryRemoveOutOfReach(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Dosyalarına şu anda ulaşılamıyor, bu yüzden oldukları yerde kalır.',
      one: 'Dosyasına şu anda ulaşılamıyor, bu yüzden olduğu yerde kalır.',
    );
    return '$_temp0';
  }

  @override
  String libraryRefusedOne(String name) {
    return '$name silinemedi';
  }

  @override
  String libraryRefusedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count indirme silinemedi',
      one: '$count indirme silinemedi',
    );
    return '$_temp0';
  }

  @override
  String libraryRefusedBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Dosyaları oldukları yerde kalır. Yalnızca listeden kaldırılsın mı?',
      one: 'Dosyası olduğu yerde kalır. Yalnızca listeden kaldırılsın mı?',
    );
    return '$_temp0';
  }

  @override
  String get libraryKeep => 'Kalsın';

  @override
  String libraryStayOutOfReach(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count indirme listede kalıyor. Klasörlerine şu anda ulaşılamıyor.',
      one: '$count indirme listede kalıyor. Klasörüne şu anda ulaşılamıyor.',
    );
    return '$_temp0';
  }

  @override
  String libraryStayRefused(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count indirme silinemedi ve listede kalıyor.',
      one: '$count indirme silinemedi ve listede kalıyor.',
    );
    return '$_temp0';
  }

  @override
  String get libraryRemoveLater =>
      'Bu henüz kaldırılamıyor. Birazdan tekrar deneyin.';

  @override
  String get libraryDeleted => 'Silindi';

  @override
  String get libraryCancelDownload => 'İndirmeyi iptal et';

  @override
  String get libraryCancelQuestion => 'Bu indirme iptal edilsin mi?';

  @override
  String libraryCancelBody(String size) {
    return 'İndirilen $size silinecek.';
  }

  @override
  String get libraryDownloadFailed => 'İndirme başarısız';

  @override
  String libraryStartFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count indirme başlatılamadı. Tekrar deneyin.',
      one: 'İndirme başlatılamadı. Tekrar deneyin.',
    );
    return '$_temp0';
  }

  @override
  String get libraryQueuedHint => 'Başka bir indirme bitince başlar.';

  @override
  String get libraryWaits => 'Kendiliğinden devam eder.';

  @override
  String get libraryWaitsNetwork =>
      'Ağ bağlantısı yok. Kendiliğinden devam eder.';

  @override
  String get libraryWaitsBusy => 'Site meşgul. Kendiliğinden devam eder.';

  @override
  String get libraryOnlyWhileOpen => 'Yalnızca SkyStream açıkken indirilir.';

  @override
  String get libraryReasonTooLarge =>
      'Bu sürücüye 4 GB\'tan büyük dosya kaydedilemiyor';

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
    return '$hours sa $minutes dk';
  }

  @override
  String libraryTimeMinutes(String minutes) {
    return '$minutes dk';
  }

  @override
  String get libraryTimeSoon => '1 dakikadan az';

  @override
  String get libraryPauseAll => 'Tümünü duraklat';

  @override
  String get libraryResumeAll => 'Tümüne devam et';

  @override
  String get libraryDownloadAgain => 'Yeniden indir';

  @override
  String get libraryWaitingNetwork => 'Ağ bağlantısı yok';

  @override
  String get libraryWaitingBusy => 'Site meşgul';

  @override
  String libraryTimeLeft(String time) {
    return '$time kaldı';
  }

  @override
  String get playerReasonUnsupported =>
      'bu tür kaynaklar bu cihazda oynatılamıyor';

  @override
  String get homePreviousSlide => 'Önceki slayt';

  @override
  String get homeNextSlide => 'Sonraki slayt';

  @override
  String get bookmarkAdded => 'Yer imlerine eklendi';

  @override
  String syncedRemoved(String title) {
    return '$title Trakt\'tan kaldırıldı';
  }

  @override
  String get exploreSource => 'Keşfet\'te ne gösterilsin?';

  @override
  String get exploreSourceMovies => 'Film ve Dizi';

  @override
  String get exploreSourceMoviesFrom => 'TMDB\'den filmler ve diziler';

  @override
  String get exploreSourceAnimeFrom => 'AniList\'ten animeler';

  @override
  String exploreSourceNamed(String source) {
    return 'Keşfet\'te gösterilen: $source';
  }

  @override
  String get exploreFilterOn => 'filtre açık';

  @override
  String get searchProvidersNone => 'Eşleşen sağlayıcı yok';

  @override
  String get homeRefresh => 'Yenile';

  @override
  String get exploreHeroFailed => 'Bu başlıklar yüklenemedi';

  @override
  String get exploreNothingMatches => 'Bu filtrelerle eşleşen bir şey yok';

  @override
  String get exploreNothingHere => 'Şu anda burada bir şey yok';

  @override
  String get settingsGroupAccounts => 'Hesaplar ve Ağ';

  @override
  String get settingsLinkElsewhere =>
      'Bu adresi telefonunuzda veya bilgisayarınızda açın';

  @override
  String get settingsLinkNotOpened => 'Bu adres açılamadı';

  @override
  String libraryEpisodeVoice(String episode, String voice) {
    return '$episode ($voice)';
  }

  @override
  String titleEpisodeNumber(int number) {
    return 'Bölüm $number';
  }

  @override
  String get titleEpisodeNoName => 'Bölüm';

  @override
  String titleEpisodesInRange(String range) {
    return 'Bölüm $range';
  }

  @override
  String titleSpokenRating(String score) {
    return 'Puanı $score';
  }

  @override
  String titleSpokenMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count dakika',
      one: '$count dakika',
    );
    return '$_temp0';
  }

  @override
  String titleSpokenMinutesLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count dakika kaldı',
      one: '$count dakika kaldı',
    );
    return '$_temp0';
  }

  @override
  String titlePlayerNotInstalled(String player) {
    return '$player kurulu değil, bu yüzden yerleşik oynatıcıda oynatıldı.';
  }

  @override
  String titlePlayerFailed(String player) {
    return '$player bunu açamadı, bu yüzden yerleşik oynatıcıda oynatıldı.';
  }

  @override
  String titlePlayerMayFail(String player) {
    return '$player bunu oynatamayabilir.';
  }

  @override
  String get sourcesRefresh => 'Yenile';

  @override
  String get sourcesDetails => 'Detaylar';

  @override
  String get sourcesDetailsHide => 'Gizle';

  @override
  String sourcesStatusAddons(int count) {
    return 'Eklenti durumu · $count';
  }

  @override
  String sourcesStatusScrapers(int count) {
    return 'Nuvio scraper\'ları · $count';
  }

  @override
  String sourcesStatusBoth(int count) {
    return 'Eklentiler ve scraper\'lar · $count';
  }

  @override
  String sourcesTriedIds(String ids) {
    return 'Denenen kimlikler: $ids';
  }

  @override
  String get sourcesCopy => 'Kopyala';

  @override
  String get sourcesCopied => 'Tanılama bilgileri kopyalandı';

  @override
  String get sourcesWhy => 'Neden?';

  @override
  String get sourcesNoLink => 'Bu kaynağın kullanılabilir bir bağlantısı yok.';

  @override
  String sourcesOpenFailed(String name) {
    return '$name açılamadı.';
  }

  @override
  String get seasonSpecials => 'Özel bölümler';

  @override
  String get libraryNoticeRunning => 'İndiriliyor';

  @override
  String get libraryNoticeFinished => 'İndirildi';

  @override
  String get libraryNoticeStopped =>
      'Durdu. Devam etmek için SkyStream\'i açın.';

  @override
  String playerNameAndState(String name, String state) {
    return '$name: $state';
  }

  @override
  String get watchParty => 'İzleme partisi';

  @override
  String get partyStart => 'İzleme partisi başlat';

  @override
  String get partyAbout =>
      'Herkes kendi eklentilerinden oynatır. Hepiniz aynı anı izlersiniz; duraklatma ve sohbet ortaktır.';

  @override
  String get partyCode => 'Katılım kodu';

  @override
  String get partyShare => 'Paylaş';

  @override
  String partyInvitation(String title, String code) {
    return 'SkyStream\'de benimle birlikte izle: $title. Ayarlar\'ı aç, “Kodla katıl” seçeneğine gir ve $code kodunu yaz.';
  }

  @override
  String get partyHere => 'Şu an burada';

  @override
  String get partyInvite => 'Davet et';

  @override
  String get partyChat => 'Sohbet';

  @override
  String partyYou(String name) {
    return '$name (siz)';
  }

  @override
  String get partyGuest => 'Misafir';

  @override
  String get partyHost => 'Ev sahibi';

  @override
  String get partyReady => 'Hazır';

  @override
  String get partyLooking => 'Kaynak arıyor';

  @override
  String get partyNoSource => 'Kaynak bulunamadı';

  @override
  String get partyAway => 'Geçici olarak yok';

  @override
  String get partyTogether => 'Birlikte başlat';

  @override
  String get partyHostStarts => 'Filmi ev sahibi başlatır.';

  @override
  String get partyComeBack => 'Filme dön';

  @override
  String get partyMissing =>
      'Eklentilerinizin hiçbirinde yok. Kendiniz bir kaynak seçin; film diğerleriyle aynı yerden oynar.';

  @override
  String get partyByHand =>
      'Bir kaynak seçin; film diğerleriyle aynı yerden oynar.';

  @override
  String get partyEveryone => 'Herkes duraklatabilir';

  @override
  String get partyLeave => 'Partiden ayrıl';

  @override
  String get partyName => 'Adınız';

  @override
  String get partyJoin => 'Kodla katıl';

  @override
  String get partyJoinLine =>
      'İzleme partisi başlatan biriyle birlikte izleyin';

  @override
  String get partyJoinNow => 'Katıl';

  @override
  String get partyCodeWrong => 'Kod, harf ve rakamlardan oluşan 8 karakterdir.';

  @override
  String get partyConnecting => 'Bağlanıyor…';

  @override
  String get partyAgain => 'Yeniden bağlanıyor…';

  @override
  String get partyNotThere =>
      'Bu kodla bir izleme partisi yok. Sona ermiş olabilir.';

  @override
  String get partyFull => 'Bu izleme partisi dolu.';

  @override
  String get partyTooMany =>
      'Çok fazla deneme yapıldı. Bir saat sonra tekrar deneyin.';

  @override
  String get partyClosed =>
      'İzleme partileri şu anda kullanılamıyor. Daha sonra tekrar deneyin.';

  @override
  String get partyOffline =>
      'İzleme partisine ulaşılamıyor. Bağlantınızı kontrol edin.';

  @override
  String get partyOver => 'İzleme partisi sona erdi.';

  @override
  String get partyMessage => 'Mesaj';

  @override
  String get partySend => 'Gönder';

  @override
  String get partyNoMessages => 'Henüz mesaj yok';

  @override
  String partyPaused(String name) {
    return '$name herkes için duraklattı';
  }

  @override
  String get partyYouPaused => 'Herkes için duraklattınız';

  @override
  String partyWaitingFor(String name) {
    return '$name bekleniyor';
  }

  @override
  String partyWaitingForMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count kişi bekleniyor',
      one: 'Bir kişi bekleniyor',
    );
    return '$_temp0';
  }

  @override
  String partyPeople(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Burada $count kişi var',
      one: 'Burada bir kişi var',
    );
    return '$_temp0';
  }

  @override
  String get partyOnlyHostPauses => 'Yalnızca ev sahibi duraklatabilir';

  @override
  String get partyOnlyHostJumps =>
      'Yalnızca ev sahibi ileri veya geri sarabilir';

  @override
  String get partyOnlyHostPicks =>
      'Ne oynatılacağını yalnızca ev sahibi seçebilir';

  @override
  String get partyGoesOn => 'Hâlâ izleme partisindesiniz.';

  @override
  String partySwitch(String title) {
    return 'Şuna geç: $title';
  }

  @override
  String get partyNoSwitch => 'Şu anda başka bir film seçilemiyor.';

  @override
  String playerOptionsSubtitles(String track) {
    return 'Seçenekler, altyazı: $track';
  }

  @override
  String get playerSeekBar => 'İlerleme çubuğu';

  @override
  String playerSpokenHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count saat',
      one: '$count saat',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count dakika',
      one: '$count dakika',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count saniye',
      one: '$count saniye',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenPlace(String time, String length) {
    return '$time, toplam $length';
  }

  @override
  String get playerShowControls => 'Kontrolleri göster';

  @override
  String get playerNextEpisode => 'Sonraki bölüm';

  @override
  String playerNextEpisodeIn(int count) {
    return 'Sonraki bölüme $count sn';
  }

  @override
  String playerNextStartsAfter(int count) {
    return '$count saniye sonra kendiliğinden başlar';
  }

  @override
  String playerNextSkips(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count filler bölüm atlanır',
      one: '$count filler bölüm atlanır',
    );
    return '$_temp0';
  }

  @override
  String get settingsNotSavedUndone => 'Bu kaydedilemedi.';

  @override
  String get settingsPlayerLine => 'Hareketler, oynatma, kalite, düğmeler';

  @override
  String get settingsPlayerGestures => 'Dokunma hareketleri';

  @override
  String get settingsPlayerPlayback => 'Oynatma';

  @override
  String get settingsPlayerControls => 'Kontroller';

  @override
  String get settingsMaximumVolume => 'En yüksek ses düzeyi';

  @override
  String settingsVolumeLouder(int percent) {
    return '%$percent · orijinalinden daha yüksek';
  }

  @override
  String settingsVolumeNoBoost(int percent) {
    return '%$percent · yükseltme yok';
  }

  @override
  String get settingsMaximumVolumeHelp =>
      '%100\'ün üzerinde oynatıcı, sesi kaydedildiğinden daha yüksek verir. Sesi kısık filmler daha iyi duyulur, sesi zaten yüksek olanlarda bozulma olabilir.';

  @override
  String get settingsQualityFilter => 'Kalite Filtresi Modu';

  @override
  String get settingsQualityFilterAll => 'Tümünü göster (yalnızca sırala)';

  @override
  String get settingsQualityFilterAllLine =>
      'Kaynaklar kalite tercihinize göre sıralanır, hiçbiri gizlenmez.';

  @override
  String get settingsQualityFilterHideBelow =>
      'Tercihin altındaki kaynakları gizle';

  @override
  String get settingsQualityFilterHideBelowLine =>
      'Yalnızca tercih ettiğiniz kalitedeki ve üzerindeki kaynaklar gösterilir. Uygun kaynak yoksa tümü gösterilir.';

  @override
  String get settingsQualityFilterHideAbove =>
      'Tercihin üstündeki kaynakları gizle';

  @override
  String get settingsQualityFilterHideAboveLine =>
      'Yalnızca tercih ettiğiniz kalitedeki ve altındaki kaynaklar gösterilir (veri tasarrufu modu). Uygun kaynak yoksa tümü gösterilir.';

  @override
  String get settingsQualityFilterNote =>
      'Bu filtrenin sınırını kalite tercihi (Wi-Fi / Mobil) belirler.';

  @override
  String get settingsSubtitlesLine => 'Varsayılan, boyut, renk, konum';

  @override
  String get settingsSubtitlesAppearance => 'Görünüm';

  @override
  String get settingsSubtitlesPreview => 'Altyazı önizlemesi';

  @override
  String get settingsNetworkLine =>
      'HTTPS üzerinden DNS, GitHub vekil sunucusu';

  @override
  String get settingsDnsLine =>
      'Uygulamanın tamamında ve eklentilerinde site adreslerini şifreli bir bağlantı üzerinden sorgular.';

  @override
  String settingsDnsSilent(String service) {
    return '$service · yanıt vermiyor, bu yüzden cihazınızın DNS\'i kullanılıyor';
  }

  @override
  String get settingsDnsAddressNeeded =>
      'https:// ile başlayan bir adres girin';

  @override
  String settingsDnsNoAnswer(String host) {
    return '$host yanıt vermiyor.';
  }

  @override
  String settingsDnsNotDns(String host) {
    return '$host yanıt veriyor, ancak HTTPS üzerinden DNS sunucusu olarak değil.';
  }

  @override
  String settingsDnsRefused(String host) {
    return '$host bu uygulamaya yanıt vermeyi reddediyor.';
  }

  @override
  String settingsDnsBlocksAds(String host) {
    return '$host · reklamları engeller';
  }

  @override
  String get settingsSaveAnyway => 'Yine de kaydet';

  @override
  String get libraryFolder => 'İndirme konumu';

  @override
  String get libraryFolderUsual => 'Bu cihazın İndirilenler klasörü';

  @override
  String get libraryFolderOther => 'Başka bir klasör';

  @override
  String get libraryFolderOtherHint => 'Kartta, sürücüde veya başka bir yerde';

  @override
  String get libraryFolderNote =>
      'Videolar orada Skystream adlı bir klasöre kaydedilir. Daha önce indirdikleriniz olduğu yerde kalır.';

  @override
  String get libraryFolderTrying =>
      'Uygulamanın oraya kaydedip kaydedemediği kontrol ediliyor…';

  @override
  String get libraryFolderFull => 'Bu klasörde yer kalmamış.';

  @override
  String get libraryFolderNotAllowed =>
      'Uygulamanın oraya kaydetme izni yok. Bunu cihazınızın ayarlarından değiştirebilirsiniz.';

  @override
  String get libraryFolderUnwritable =>
      'Uygulama bu klasöre kaydedemiyor. Lütfen başka bir klasör seçin.';

  @override
  String get libraryFolderGone =>
      'Bu klasöre ulaşılamıyor. Sürücüsü veya kartı hâlâ takılı mı?';

  @override
  String get libraryFolderNoWindow =>
      'Bu cihazda klasör seçmenin bir yolu yok.';

  @override
  String get libraryParallel => 'Eş zamanlı indirmeler';

  @override
  String libraryParallelCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Aynı anda $count indirme',
      one: 'Teker teker',
    );
    return '$_temp0';
  }

  @override
  String get libraryConnections => 'İndirme başına bağlantı';

  @override
  String libraryConnectionsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count bağlantı',
      one: 'Tek bağlantı',
    );
    return '$_temp0';
  }

  @override
  String get libraryConnectionsNote =>
      'Daha fazla bağlantı daha hızlı olabilir. Bazı siteler yalnızca bir bağlantıya izin verir.';

  @override
  String get searchMoviesAndShows => 'Film ve Dizi';

  @override
  String searchIn(String what) {
    return 'Arama yeri: $what';
  }

  @override
  String searchStatusProviders(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sağlayıcı',
      one: '$count sağlayıcı',
    );
    return '$_temp0';
  }

  @override
  String searchStatusAnswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count yanıtladı',
      one: '$count yanıtladı',
    );
    return '$_temp0';
  }

  @override
  String searchStatusAllAnswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'tümü yanıtladı',
      one: 'yanıtladı',
    );
    return '$_temp0';
  }

  @override
  String searchStatusFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count başarısız',
      one: '$count başarısız',
    );
    return '$_temp0';
  }

  @override
  String searchStatusSiteChecks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count site doğrulaması',
      one: '$count site doğrulaması',
    );
    return '$_temp0';
  }

  @override
  String get searchOneSearching => 'Aranıyor…';

  @override
  String get searchOneSiteCheck => 'Site doğrulaması bekleniyor';

  @override
  String searchOneSoFar(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Şimdilik $count sonuç',
      one: 'Şimdilik $count sonuç',
    );
    return '$_temp0';
  }

  @override
  String get gridAddonGone => 'Bu eklenti kapalı veya artık kurulu değil';

  @override
  String get gridManageAddons => 'Eklentileri yönet';

  @override
  String get exploreSourceStremioFrom => 'Eklentilerinizden kataloglar';

  @override
  String get exploreStremio => 'Stremio\'yu keşfet';

  @override
  String exploreAddonCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count eklenti',
      one: '$count eklenti',
    );
    return '$_temp0';
  }

  @override
  String exploreCatalogCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count katalog',
      one: '$count katalog',
    );
    return '$_temp0';
  }

  @override
  String get exploreNoStreams =>
      'Eklentilerinizin hiçbiri henüz kaynak bulmuyor. Bir şey oynatmak için kaynak bulan bir eklenti kurun.';

  @override
  String get exploreNoAddons => 'Henüz eklenti yok';

  @override
  String get exploreNoAddonsHint =>
      'Kataloglar için Cinemeta\'yı, ardından kaynak bulan bir eklenti kurun.';

  @override
  String get exploreNoCatalogs => 'Göz atılacak katalog yok';

  @override
  String get exploreNoCatalogsHint =>
      'Eklentilerinizin hiçbirinde katalog yok. Cinemeta\'da var.';

  @override
  String get exploreCatalogsEmpty => 'Kataloglarınız şu anda boş';

  @override
  String get exploreSearchNone => 'Sonuç bulunamadı';

  @override
  String get exploreSearchNoneHint =>
      'Başka bir başlık deneyin veya yazımı kontrol edin.';

  @override
  String homeCheckRunning(String site) {
    return '$site otomatik doğrulanıyor…';
  }

  @override
  String get playerPlaysFromStartOnly =>
      'Bu kaynakta ileri veya geri sarılamıyor. Yalnızca baştan oynatılıyor.';

  @override
  String get playerMinuteMissing => 'Bu videonun yaklaşık bir dakikası eksik.';

  @override
  String get playerSubtitlesNotLoaded => 'Bu altyazılar yüklenemedi.';

  @override
  String get playerAudioNotPlayable => 'Bu ses rayı oynatılamıyor.';

  @override
  String get playerReasonUndecodable =>
      'bu cihaz bu video biçimini oynatamıyor';

  @override
  String get settingsDefaultPlayerNote =>
      'Diğer oynatıcının önceden kurulmuş olması gerekir. Orada izledikleriniz geçmişinize eklenmez.';

  @override
  String get settingsLinkQrCode => 'Bu adresin QR kodu';

  @override
  String get accountSubtitleServices => 'Altyazı hizmetleri';

  @override
  String get accountBuiltIn => 'Yerleşik erişim';

  @override
  String get accountOwnKey => 'Kendi API anahtarınız';

  @override
  String get accountKeySaved => 'API anahtarı kaydedildi';

  @override
  String get accountNotSet => 'Ayarlanmadı';

  @override
  String accountSignedInAs(String name) {
    return '$name olarak oturum açıldı';
  }

  @override
  String accountSetUp(String service) {
    return '$service ayarlandı.';
  }

  @override
  String get accountKeyOptional => 'API anahtarı (isteğe bağlı)';

  @override
  String get accountKeyNeeded => 'API anahtarınızı girin.';

  @override
  String get accountBothOrNeither =>
      'Adı ve parolayı birlikte doldurun veya ikisini de boş bırakın.';

  @override
  String get accountShowPassword => 'Parolayı göster';

  @override
  String get accountCreate => 'Hesap oluştur';

  @override
  String get accountGetKey => 'Anahtarı al';

  @override
  String get accountSubDlFetch =>
      'Veya anahtarın alınması için oturum açın. Parolanız saklanmaz.';

  @override
  String accountKeyUnknown(String service) {
    return '$service bu anahtarı tanımıyor. Hesabınızdan yeniden kopyalayın.';
  }

  @override
  String accountSignInRefused(String service) {
    return '$service bu adı veya parolayı kabul etmiyor.';
  }

  @override
  String accountWithoutKey(String service) {
    return 'Bu $service hesabının henüz bir anahtarı yok. Web sitesinde bir tane oluşturun.';
  }

  @override
  String accountNoAnswer(String service) {
    return '$service hizmetine ulaşılamıyor. Bağlantınızı kontrol edin.';
  }

  @override
  String accountPause(String service) {
    return '$service biraz beklemenizi istiyor. Daha sonra tekrar deneyin.';
  }

  @override
  String accountPauseMinutes(String service, int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other:
          '$service biraz beklemenizi istiyor. $minutes dakika sonra tekrar deneyin.',
      one:
          '$service biraz beklemenizi istiyor. $minutes dakika sonra tekrar deneyin.',
    );
    return '$_temp0';
  }

  @override
  String accountBlocked(String service) {
    return '$service veri yerine bir web sayfasıyla yanıt verdi. Ağınız veya bir bot doğrulaması bunu engelliyor olabilir. Başka bir ağ deneyin.';
  }

  @override
  String accountBlockedTryDns(String service) {
    return '$service veri yerine bir web sayfasıyla yanıt verdi. Ağınız veya bir bot doğrulaması bunu engelliyor olabilir. Başka bir ağ deneyin veya HTTPS üzerinden DNS (DoH) seçeneğini etkinleştirin: Ayarlar › Ağ.';
  }

  @override
  String accountUnreadable(String service) {
    return '$service, SkyStream\'in anlamadığı bir yanıt verdi.';
  }

  @override
  String get accountUnprotected =>
      'Bu bilgisayarın korumalı depolama alanı SkyStream\'in oturum bilgilerini kabul etmiyor. Bu bilgiler uygulamanın kendi ayar dosyasında tutuluyor; diğer programlar onları orada okuyabilir.';

  @override
  String get settingsIntegrations => 'Entegrasyonlar ve Meta Veriler';

  @override
  String get settingsIntegrationsLine => 'TMDB anahtarı, atlama düğmeleri';

  @override
  String get settingsMetadata => 'Meta veriler';

  @override
  String get settingsSkipping => 'Atlama düğmeleri';

  @override
  String get settingsAnimeSkip => 'AnimeSkip';

  @override
  String get settingsAnimeSkipLine =>
      'Animelerin giriş ve kapanışını bulur · Beta';

  @override
  String get settingsIntroDb => 'IntroDB';

  @override
  String get settingsIntroDbLine => 'Dizilerin girişini bulur · Beta';

  @override
  String get accountTmdbKey => 'TMDB API anahtarı';

  @override
  String get accountTmdbNuvio => 'Nuvio\'nun anahtarı kullanılıyor';

  @override
  String get accountTmdbMissing =>
      'Ayarlanmadı. Keşfet sayfası ve afişler için gerekli.';

  @override
  String get accountTmdbHelp =>
      'Keşfet\'teki filmler ve diziler, afişler ve açıklamalar TMDB\'den gelir. Kendi anahtarınızı almak ücretsizdir.';

  @override
  String get accountTmdbLongToken =>
      'Bu, TMDB\'nin uzun erişim belirteci. Bunun yerine daha kısa olan API anahtarını kopyalayın.';

  @override
  String get accountTmdbEnter => 'TMDB anahtarı gir';

  @override
  String get accountNuvioTmdbKey => 'Nuvio\'nun TMDB anahtarını kaldır';

  @override
  String get accountNuvioTmdbKeyLine =>
      'Nuvio eklentileri için daha önce kaydedildi';

  @override
  String get accountNuvioTmdbRemove =>
      'Nuvio\'nun TMDB anahtarı kaldırılsın mı?';

  @override
  String get accountNuvioTmdbRemoveBody =>
      'Bundan sonra Nuvio eklentileri, uygulamanın geri kalanıyla aynı anahtarı kullanır.';

  @override
  String accountSignInEnded(String service) {
    return '$service oturumunuz sona erdi.';
  }

  @override
  String get accountSignInAgain => 'Yeniden oturum açın: Ayarlar › Hesaplar.';

  @override
  String get accountTrakt => 'Trakt';

  @override
  String get accountSimkl => 'Simkl';

  @override
  String get accountMyAnimeList => 'MyAnimeList';

  @override
  String get accountAniList => 'AniList';

  @override
  String get accountTracking => 'İzleme takibi';

  @override
  String get accountSectionLine =>
      'Altyazılar, izleme takibi, Debrid ve daha fazlası';

  @override
  String get accountConnected => 'Bağlı';

  @override
  String get accountNotConnected => 'Bağlı değil';

  @override
  String get accountEnded => 'Bu oturum sona erdi. Yeniden oturum açın.';

  @override
  String get accountStuck =>
      'SkyStream bu oturum bilgilerini okuyamıyor. Tekrar deneyin veya yeniden oturum açın.';

  @override
  String get accountStuckKeyring =>
      'SkyStream bu oturum bilgilerini okuyamıyor. Anahtarlığınızın kilidini açın veya yeniden oturum açın.';

  @override
  String accountConnect(String service) {
    return '$service hesabını bağla';
  }

  @override
  String accountCodeHelpOpen(String service) {
    return '$service sayfasını açın ve orada SkyStream\'e izin verin. Kod sizin için doldurulur.';
  }

  @override
  String get accountCodeHelpScan => 'Veya QR kodunu telefonunuzla tarayın.';

  @override
  String get accountCodeHelpTv =>
      'QR kodunu telefonunuzla tarayın veya herhangi bir cihazda adrese gidip kodu yazın. Ardından orada SkyStream\'e izin verin.';

  @override
  String accountCodeOpen(String site) {
    return '$site sitesini aç';
  }

  @override
  String get accountCodeCopy => 'Kodu kopyala';

  @override
  String get accountCodeAsking => 'Kod alınıyor…';

  @override
  String accountCodeWaiting(String service) {
    return '$service bekleniyor…';
  }

  @override
  String accountCodeTrying(String service) {
    return '$service hizmetine ulaşılamıyor. Yeniden deneniyor…';
  }

  @override
  String accountCodeNoBrowser(String address) {
    return 'Tarayıcı açılmadı. Herhangi bir cihazda $address adresine gidip kodu yazın.';
  }

  @override
  String get accountCodeExpired => 'Kodun süresi doldu.';

  @override
  String get accountCodeNew => 'Yeni kod al';

  @override
  String accountDeclined(String service) {
    return '$service sayfasında izin vermediniz.';
  }

  @override
  String accountReadOnly(String service) {
    return '$service yalnızca okuma izni verdi, bu yüzden hiçbir şey gönderilemedi. SkyStream\'e yazma izni de verin.';
  }

  @override
  String accountWrongApp(String service) {
    return '$service, SkyStream\'in bu sürümünü kabul etmiyor. Güncelleme işe yarayabilir.';
  }

  @override
  String get accountNotKept =>
      'Bu cihaz oturum bilgilerini saklayamadı, bu yüzden hesap bağlanamadı.';

  @override
  String get accountNoOwnBrowser =>
      'SkyStream\'in kendi tarayıcısı başlatılamıyor.';

  @override
  String get accountNoOwnBrowserWindows =>
      'SkyStream\'in kendi tarayıcısı başlatılamıyor. Windows 10\'da bunun için Microsoft\'un WebView2 Runtime programı gerekir.';

  @override
  String accountNotConnectedTitle(String service) {
    return '$service hesabı bağlanamadı';
  }

  @override
  String accountIsConnected(String service) {
    return '$service bağlandı.';
  }

  @override
  String get accountDisconnect => 'Bağlantıyı kes';

  @override
  String accountDisconnectAsk(String service) {
    return '$service bağlantısı kesilsin mi?';
  }

  @override
  String accountDisconnectBody(String service) {
    return 'İzledikleriniz $service hesabınızda kalır.';
  }

  @override
  String accountDisconnectWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count izleme kaydı henüz gönderilmedi ve kaybolacak.',
      one: '$count izleme kaydı henüz gönderilmedi ve kaybolacak.',
    );
    return '$_temp0';
  }

  @override
  String accountEndedTitle(String service) {
    return '$service oturumunuz sona erdi';
  }

  @override
  String accountStuckTitle(String service) {
    return 'SkyStream, $service oturum bilgilerinizi okuyamıyor';
  }

  @override
  String accountRenewBody(String service) {
    return 'İzlediklerinizi eşitlemeye devam etmek için yeniden oturum açın. Bağlantıyı keserseniz izledikleriniz $service hesabınızda kalır.';
  }

  @override
  String accountRenewWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count izleme kaydı henüz gönderilmedi. Bağlantıyı keserseniz kaybolur.',
      one:
          '$count izleme kaydı henüz gönderilmedi. Bağlantıyı keserseniz kaybolur.',
    );
    return '$_temp0';
  }

  @override
  String get accountRenew => 'Yeniden oturum aç';

  @override
  String get playerTooHeavy => 'Bu video bu cihaz için çok ağır.';

  @override
  String playerTooHeavyLighter(String options, String tab) {
    return 'Bu video bu cihaz için çok ağır. Daha hafifi: $options › $tab';
  }

  @override
  String get playerReasonNotSafe =>
      'bağlantı güvenli değil, cihazınızın tarihini ve saatini kontrol edin';

  @override
  String get playerReasonLinkGone => 'kaynağın bağlantısı artık çalışmıyor';

  @override
  String get playerPanelSourceSoftware => 'Yazılımla çözülüyor';

  @override
  String get playerPanelSourceChecked => 'Site doğrulaması geçildi';

  @override
  String get playerPanelAudioUnread => 'Ses rayları okunamadı';

  @override
  String get playerPanelAudioDelayKept => 'Bu başlık için hatırlanır';

  @override
  String get playerPanelTrackForced => 'Zorunlu';

  @override
  String get playerPanelTrackSdh => 'SDH';

  @override
  String get playerPanelTrackCommentary => 'Sesli yorum';

  @override
  String get playerPanelSubtitleFailed => 'Yüklenemedi · Yeniden Dene';

  @override
  String get playerPanelSubtitleUnread => 'Altyazılar okunamadı';

  @override
  String get playerPanelSubtitleNoEpisode => 'Bu bölüm dosyada yok';

  @override
  String get playerPanelSubtitleNoPicker =>
      'Bu cihazda dosya seçecek bir uygulama yok';

  @override
  String get playerPanelSubtitleSecond => 'İkinci altyazı';

  @override
  String get playerSearchAllLanguages => 'Tüm diller';

  @override
  String get playerStyleStyled => 'Stilli altyazılar';

  @override
  String get playerStyleAsMade => 'Özgün hâliyle';

  @override
  String get playerStyleMine => 'Kendi stilim';

  @override
  String get playerStatsEngine => 'Motor';

  @override
  String get playerStatsPicture => 'Görüntü';

  @override
  String get playerStatsVideo => 'Video';

  @override
  String get playerStatsHardware => 'donanım';

  @override
  String get playerStatsSoftware => 'yazılım';

  @override
  String get playerStatsBuffer => 'Arabellek';

  @override
  String get playerStatsDropped => 'Atlanan kareler';

  @override
  String get playerStatsRow => 'Oynatma istatistikleri';

  @override
  String get playerStatsRowLine =>
      'Filmin üzerinde dekoder, bit hızı, arabellek ve atlanan kareleri gösterir';

  @override
  String get playerSeekPicturesRow => 'İlerleme çubuğunda önizleme';

  @override
  String get playerSubtitleLanguageAuto =>
      'Uygulamanın dili; bu dilde altyazı yoksa İngilizce';

  @override
  String playerStartupTrying(String source) {
    return '$source deneniyor';
  }

  @override
  String get playerStartupChecking => 'Kaynaklar kontrol ediliyor…';

  @override
  String get playerStartupHeld => 'Bir kaynak seçin';

  @override
  String get playerStartupChooseFile => 'Bir dosya seçin';

  @override
  String playerStartupFiles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count dosya',
      one: '$count dosya',
    );
    return '$_temp0';
  }

  @override
  String get playerStartupTryAgain => 'Yeniden Dene';

  @override
  String get playerStartupElsewhere => 'Başka bir oynatıcıda aç';

  @override
  String playerStartupElsewhereIn(String player) {
    return '$player ile aç';
  }

  @override
  String playerStartupElsewhereLost(String player, String headers) {
    return '$player şunları gönderemiyor: $headers. Bu kaynak bunları gerektirebilir.';
  }

  @override
  String playerStartupElsewhereOver(String player) {
    return '$player baştan başlatır.';
  }

  @override
  String playerStartupElsewhereMissing(String player) {
    return '$player bu cihazda yok.';
  }

  @override
  String playerStartupElsewhereFailed(String player) {
    return '$player bağlantıyı açmadı.';
  }

  @override
  String get nuvioSearchForStreams => 'Kaynak ara';

  @override
  String get stremioSearchAddons => 'Stremio eklentilerinde ara';

  @override
  String sourcesDebridSending(String service) {
    return 'Magnet gönderiliyor: $service…';
  }

  @override
  String get sourcesDebridReading => 'Torrent içeriği okunuyor…';

  @override
  String sourcesDebridPreparing(String service) {
    return '$service: hazırlanıyor…';
  }

  @override
  String sourcesDebridFetching(String service, int percent) {
    return '$service: %$percent indirildi';
  }

  @override
  String get sourcesDebridUnlocking => 'Doğrudan bağlantı alınıyor…';

  @override
  String get titleForgetFailed => 'Bu başlık geçmişten kaldırılamadı';

  @override
  String get titleStillLoading =>
      'Hâlâ yükleniyor. Bu, her zamankinden uzun sürüyor.';

  @override
  String get titleOpening => 'Açılıyor…';

  @override
  String get titleBookmarked => 'Yer imlerinde';

  @override
  String get titleNameCopied => 'Panoya kopyalandı';

  @override
  String titleRuntimeShort(int count) {
    return '$count dk';
  }

  @override
  String titleRuntimeHours(int hours) {
    return '$hours sa';
  }

  @override
  String titleRuntimeLong(int hours, int minutes) {
    return '$hours sa $minutes dk';
  }

  @override
  String titleEpisodeOfSeason(int number, int season) {
    return 'Sezon $season, Bölüm $number';
  }

  @override
  String get titleNextEpisode => 'Sonraki bölüm';

  @override
  String titleAirsIn(String episode) {
    return '$episode · yayına kalan süre';
  }

  @override
  String get titleAiringNow => 'Şu anda yayında';

  @override
  String titleDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days gün',
      one: '$days gün',
    );
    return '$_temp0';
  }

  @override
  String titleHours(int hours) {
    return '$hours sa';
  }

  @override
  String get titleSortAscending => 'Bölümleri sırala, artan';

  @override
  String get titleSortDescending => 'Bölümleri sırala, azalan';

  @override
  String titleSpokenRange(int from, int to) {
    return '$from ile $to arasındaki bölümler';
  }

  @override
  String titleChangeRange(String episodes) {
    return '$episodes, aralığı değiştir';
  }

  @override
  String titlePlaySpecial(String label, int episode) {
    return '$label Özel Bölüm $episode';
  }

  @override
  String titleSpecialNumber(int episode) {
    return 'Özel Bölüm $episode';
  }

  @override
  String get titleMarkWatched => 'İzlendi olarak işaretle';

  @override
  String get titleMarkUnwatched => 'İzlenmedi olarak işaretle';

  @override
  String get titleMarkUpTo => 'Bu ve öncekileri izlendi olarak işaretle';

  @override
  String titleMarkedWatched(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString bölüm izlendi olarak işaretlendi',
      one: '$countString bölüm izlendi olarak işaretlendi',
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
      other: '$countString bölüm izlenmedi olarak işaretlendi',
      one: '$countString bölüm izlenmedi olarak işaretlendi',
    );
    return '$_temp0';
  }

  @override
  String titleUndoMarks(String what) {
    return 'Geri al: $what';
  }

  @override
  String titleUndoIsAbove(String what) {
    return '$what. Geri al düğmesi bölümlerin üstünde.';
  }

  @override
  String get titleMarksUndone => 'Geri alındı';

  @override
  String get titleUndoFailed => 'Geri alınamadı. Tekrar deneyin.';

  @override
  String titleMarkNoSeason(String season) {
    return '$season yüklenemedi. Hiçbir şey işaretlenmedi.';
  }

  @override
  String get titleMarksNotSaved => 'Kaydedilemedi. Hiçbir şey işaretlenmedi.';

  @override
  String titleLoadingSeason(String season) {
    return '$season yükleniyor…';
  }

  @override
  String get titleSelectEpisodes => 'Bölümleri seç';

  @override
  String get titleSelectThis => 'Seç';

  @override
  String titleSelectedCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString seçildi';
  }

  @override
  String get titleSelectAll => 'Tümünü seç';

  @override
  String titleSelectWhole(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Tümü ($countString)';
  }

  @override
  String get titleSelectSeasons => 'Tüm sezonlar';

  @override
  String get titleStopSelecting => 'Seçimi bitir';

  @override
  String get titleUnwatched => 'İzlenmedi';

  @override
  String titleSelectNoSeason(String season) {
    return '$season yüklenemedi. Başka bölüm seçilmedi.';
  }

  @override
  String get titleFiller => 'Filler';

  @override
  String get titleRecap => 'Özet bölüm';

  @override
  String get titleSkipFiller => 'Filler bölümleri atla';

  @override
  String get titleSkipFillerLine => 'Filler ve özet bölümleri';

  @override
  String get titleCast => 'Oyuncular';

  @override
  String titleCastVoice(String name) {
    return 'Seslendiren: $name';
  }

  @override
  String get titleTrailers => 'Fragmanlar ve Ekstralar';

  @override
  String get titleTrailer => 'Fragman';

  @override
  String titleTrailerNumber(int number) {
    return 'Fragman $number';
  }

  @override
  String titleSourcesHaving(int having, int asked) {
    String _temp0 = intl.Intl.pluralLogic(
      asked,
      locale: localeName,
      other: '$asked sağlayıcı',
      one: '$asked sağlayıcı',
    );
    return '$having / $_temp0';
  }

  @override
  String titleSourcesSearched(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sağlayıcıda arandı',
      one: '$count sağlayıcıda arandı',
    );
    return '$_temp0';
  }

  @override
  String titleSourcesUnanswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sağlayıcı yanıt vermedi',
      one: '$count sağlayıcı yanıt vermedi',
    );
    return '$_temp0';
  }

  @override
  String get titleSourcesSearching => 'Sağlayıcılarınızda aranıyor';

  @override
  String get titleMoreLikeThis => 'Benzer Başlıklar';

  @override
  String get nuvioChooseEpisode => 'Bir bölüm seç';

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
    return 'Eklentilerde ara: S$season E$episode';
  }

  @override
  String stremioAddonCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count eklenti',
      one: '$count eklenti',
    );
    return '$_temp0';
  }

  @override
  String sourcesCountNotSaved(int count, int others) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count kaynak',
      one: '$count kaynak',
    );
    return '$_temp0, kaydedilemeyen $others tane daha';
  }

  @override
  String get titleTorrentsStay =>
      'Torrentler bu cihazda yerleşik oynatıcıda oynatılır.';

  @override
  String titleTorrentRefused(String player) {
    return 'Sistem, $player açıkken SkyStream\'in arka planda çalışmasına izin vermedi; bu yüzden video yerleşik oynatıcıda açıldı.';
  }

  @override
  String titleTorrentUnclear(String player) {
    return 'Bu torrentte birden fazla video var ve $player hangisini istediğinizi soramıyor; bu yüzden video yerleşik oynatıcıda açıldı.';
  }

  @override
  String get sourcesByHand => 'Elle ara';

  @override
  String get sourcesByHandHelp =>
      'Bir başlık veya TMDB kimliği yazın. Yalnızca Nuvio scraper\'larında yeniden aranır.';

  @override
  String get sourcesByHandField => 'Başlık veya TMDB kimliği';

  @override
  String get sourcesByHandNeedsKey =>
      'TMDB anahtarı olmadan yalnızca kimlik çalışır, örneğin tmdb:603.';

  @override
  String get sourcesByHandImdbNeedsKey =>
      'IMDb kimliği için TMDB anahtarı gerekir. TMDB kimliği anahtarsız da çalışır.';

  @override
  String get sourcesByHandIsFilm => 'Bu adres bir filme ait, bu ise bir dizi.';

  @override
  String get sourcesByHandIsSeries =>
      'Bu adres bir diziye ait, bu ise bir film.';

  @override
  String get sourcesByHandFailed =>
      'TMDB\'de arama yapılamadı. Kimlik yine de çalışır.';

  @override
  String sourcesByHandId(String id) {
    return 'TMDB kimliği $id';
  }

  @override
  String get sourcesByHandReset => 'Sıfırla';

  @override
  String sourcesSearchingFor(String title) {
    return 'Aranıyor: $title';
  }

  @override
  String get titleFindStreams => 'Kaynaklara git';

  @override
  String get titleDirectLinks => 'Diğer kaynaklar';

  @override
  String get titleDirectFromScrapers =>
      'TMDB kimliğiyle bulunan kaynaklar, en iyisi en üstte.';

  @override
  String get titleDirectFromAddons => 'Eklentilerinizden, en iyisi en üstte.';

  @override
  String get titleDirectFromBoth =>
      'Eklentilerinizden ve scraper\'larınızdan, en iyisi en üstte.';

  @override
  String get titleStreamsFromAddons => 'Etkin eklentilerinizden kaynaklar';

  @override
  String get titleNoAddonHasIt =>
      'Eklentilerinizin hiçbirinde bu başlık için kaynak yok.';

  @override
  String get titleNoDirectNotLinked =>
      'Bu anime TMDB ile eşleştirilmemiş, bu yüzden başka kaynak bulunamıyor.';

  @override
  String get titleNoDirectNeedsKey =>
      'Uygulamanın TMDB anahtarı yok, bu yüzden başka kaynak bulunamıyor.';

  @override
  String get titleNoDirectKeyRefused =>
      'TMDB, anahtarı reddetti, bu yüzden başka kaynak bulunamıyor.';

  @override
  String get titleNoDirectUnreachable =>
      'TMDB\'ye ulaşılamadı, bu yüzden başka kaynak bulunamıyor.';

  @override
  String get titleDetailRelease => 'Yayın yılı';

  @override
  String get titleDetailAwards => 'Ödüller';

  @override
  String get titleDetailAddon => 'Eklenti';

  @override
  String get titleDetailImdbId => 'IMDb kimliği';

  @override
  String get titleStatusRumored => 'Söylenti';

  @override
  String get titleStatusPlanned => 'Planlanıyor';

  @override
  String get titleStatusInProduction => 'Yapım aşamasında';

  @override
  String get titleStatusPostProduction => 'Yapım sonrası';

  @override
  String get titleStatusReleased => 'Yayınlandı';

  @override
  String get titleStatusReturning => 'Devam eden dizi';

  @override
  String get titleStatusEnded => 'Sona erdi';

  @override
  String get titleStatusPilot => 'Pilot bölüm';

  @override
  String get titleStatusNotReleased => 'Henüz çıkmadı';

  @override
  String get titleStatusOnHiatus => 'Ara verildi';

  @override
  String titleCreditDirector(String names) {
    return 'Yönetmen: $names';
  }

  @override
  String titleCreditCreator(String names) {
    return 'Yaratıcı: $names';
  }

  @override
  String titleCreditWriter(String names) {
    return 'Senarist: $names';
  }

  @override
  String titleNamesAndOthers(String names, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$names ve $count kişi daha',
      one: '$names ve $count kişi daha',
    );
    return '$_temp0';
  }

  @override
  String get downloadIsQueued => 'İndirme sırada';

  @override
  String get downloadIsStarting => 'İndirme başlatılıyor';

  @override
  String downloadIsRunning(String percent) {
    return 'İndiriliyor $percent';
  }

  @override
  String get downloadIsPaused => 'İndirme duraklatıldı';

  @override
  String get downloadIsWaiting => 'İndirme bekliyor';

  @override
  String downloadPercentSpoken(int percent) {
    final intl.NumberFormat percentNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String percentString = percentNumberFormat.format(percent);

    return 'yüzde $percentString';
  }

  @override
  String get titleDetailWriter => 'Senarist';

  @override
  String get titleProduction => 'Yapım';

  @override
  String titleTagline(String tagline) {
    return '“$tagline”';
  }

  @override
  String get titleSelectSource => 'Kaynak Seç';

  @override
  String get titleDownloadChecking => 'Kontrol ediliyor…';

  @override
  String get titleDownloadSizeUnknown => 'Boyut bilinmiyor';

  @override
  String get titleDownloadToUsual => 'İndirilenler klasörünüze kaydedilecek';

  @override
  String titleDownloadToFolder(String folder) {
    return '$folder klasörüne kaydedilecek';
  }

  @override
  String get titleDownloadToApp =>
      'SkyStream\'in kendi dosyalarına kaydedilecek';

  @override
  String get titleDownloadNone => 'Bu kaynakların hiçbiri kaydedilemiyor.';

  @override
  String get titleDownloadBegun => 'İndirme başladı';

  @override
  String titleDownloadMore(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Ardından her biri bunun gibi bir kaynaktan $countString bölüm daha',
      one: 'Ardından bunun gibi bir kaynaktan $countString bölüm daha',
    );
    return '$_temp0';
  }

  @override
  String titleDownloadFirstOf(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString bölümden ilki';
  }

  @override
  String titleDownloadsBegun(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString bölüm indiriliyor',
      one: '$countString bölüm indiriliyor',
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

    return '$totalString bölümden yalnızca $countString tanesi indirmelerinize eklenebildi.';
  }

  @override
  String get titleDownloadOpenSettings => 'Cihaz ayarları';

  @override
  String get titleNoEpisodesNotLinked =>
      'Bu anime TMDB ile eşleştirilmemiş, bu yüzden bölümleri listelenemiyor.';

  @override
  String get titleNoEpisodesNeedsKey =>
      'Uygulamanın TMDB anahtarı yok, bu yüzden bölümler listelenemiyor.';

  @override
  String get titleNoEpisodesKeyRefused =>
      'TMDB, anahtarı reddetti, bu yüzden bölümler listelenemiyor.';

  @override
  String get titleNoEpisodesUnreachable =>
      'TMDB\'ye ulaşılamadı, bu yüzden bölümler listelenemiyor.';

  @override
  String get titleCopyOutOfReach =>
      'İndirilen kopyaya ulaşılamıyor. Kart veya sürücü bağlı mı?';

  @override
  String get titleSelectEpisode => 'Bölüm Seç';

  @override
  String get playerReasonLinkNotRenewed =>
      'kaynağın bağlantısının süresi doldu ve yenilenemedi';

  @override
  String get extFilesMissing => 'Dosyaları eksik';

  @override
  String get extFaultEmpty => 'Bir adres veya kod girin';

  @override
  String get extFaultEmptyAddress => 'Bir adres girin';

  @override
  String get extFaultBadAddress => 'Bu ne bir web adresi ne de bir kod';

  @override
  String get extFaultNoAddress => 'Bu bir web adresi değil';

  @override
  String get extFaultUnknownCode =>
      'Bu koda sahip bir depo yok. Yazımını kontrol edin.';

  @override
  String get extFaultCodeServiceBusy =>
      'Kodları bilen hizmet meşgul. Bir dakika sonra tekrar deneyin veya deponun kendi adresini girin.';

  @override
  String extFaultWebPage(String what) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'Bu adres bir web sayfası açıyor. Bir eklentinin kendi adresi bir dosyaya, genellikle manifest.json dosyasına götürür.',
      'other': 'Bu adres bir web sayfası açıyor. Bir deponun kendi adresi, genellikle .json ile biten bir dosyaya götürür.',
    });
    return '$_temp0';
  }

  @override
  String extFaultNotARepository(String what) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'Bu adreste bir dosya var, ancak bu bir eklenti değil',
      'other': 'Bu adreste bir dosya var, ancak bu bir depo değil',
    });
    return '$_temp0';
  }

  @override
  String get extFaultBroken =>
      'Dosyası bozuk ve okunamıyor. Bunu yalnızca sahibi düzeltebilir.';

  @override
  String get extFaultChangedKind =>
      'Bu adreste artık eskisinden farklı bir şey var. Önce kaldırın, sonra yeniden ekleyin.';

  @override
  String get extFollowAgain =>
      'Bu adreste artık bir depo listesi değil, tek bir depo var. Takibi bırakıp adresi yeniden ekleyin.';

  @override
  String get extFaultEmptyList => 'Kurulacak bir şey listelemiyor';

  @override
  String extFaultTooMany(String count) {
    return 'Bu uygulamanın okuyabileceğinden fazlasını listeliyor (en çok $count)';
  }

  @override
  String extFaultNoHost(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host bulunamadı. Bağlantınızı ve adresi kontrol edin.',
      'other': 'Bu adres bulunamadı. Adresi ve bağlantınızı kontrol edin.',
    });
    return '$_temp0';
  }

  @override
  String extFaultNoConnection(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes':
          '$host sitesine bağlanılamadı. Bağlantınızı kontrol edin veya daha sonra deneyin.',
      'other':
          'Bağlanılamadı. Bağlantınızı kontrol edin veya daha sonra deneyin.',
    });
    return '$_temp0';
  }

  @override
  String extFaultTimeout(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host çok geç yanıt veriyor. Daha sonra tekrar deneyin.',
      'other': 'Yanıt vermesi çok uzun sürüyor. Daha sonra tekrar deneyin.',
    });
    return '$_temp0';
  }

  @override
  String extFaultInsecure(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes':
          '$host sitesiyle bağlantı güvenli değil. Cihazınızın tarihini ve saatini kontrol edin.',
      'other': 'Bağlantı güvenli değil. Cihazınızın tarihini ve saatini kontrol edin.',
    });
    return '$_temp0';
  }

  @override
  String extFaultGithubProxy(String reason) {
    return '$reason Bulunduğunuz yerde GitHub engelliyse “GitHub vekil sunucusu” seçeneğini etkinleştirin.';
  }

  @override
  String get extFaultNotFound => 'Bu adreste hiçbir şey yok';

  @override
  String extFaultRefused(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host bu uygulamaya yanıt vermeyi reddediyor',
      'other': 'Bu uygulamaya yanıt vermeyi reddediyor',
    });
    return '$_temp0';
  }

  @override
  String extFaultRateLimited(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes':
          '$host biraz beklemenizi istiyor. Birkaç dakika sonra tekrar deneyin.',
      'other': 'Biraz beklemenizi istiyor. Birkaç dakika sonra tekrar deneyin.',
    });
    return '$_temp0';
  }

  @override
  String extFaultServerError(String known, String host, String number) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host şu anda sorun yaşıyor (hata $number). Daha sonra deneyin.',
      'other':
          'Sunucusu şu anda sorun yaşıyor (hata $number). Daha sonra deneyin.',
    });
    return '$_temp0';
  }

  @override
  String extFaultTooLarge(String size) {
    return 'Yüklenemeyecek kadar büyük (en çok $size)';
  }

  @override
  String get extFaultNoRoom =>
      'Depolarınızın toplamı çok büyük. Önce birini kaldırın.';

  @override
  String get extFaultBadDownload => 'İndirilen dosya bozuk';

  @override
  String get extFaultWrongPlugin =>
      'İndirilen eklenti, listelenenden farklı olduğu için kurulmadı';

  @override
  String get extFaultNameClash =>
      'Kurulu bir eklenti aynı klasör adını kullanıyor';

  @override
  String get extFaultReservedName =>
      'Adı bu uygulamaya ait olduğu için kurulamıyor';

  @override
  String get extFaultNoSpace => 'Bu cihazda yer kalmadı';

  @override
  String get extFaultMemory =>
      'Bu cihazın verebileceğinden fazla bellek (RAM) gerektiriyor';

  @override
  String get extFaultHung =>
      'İki kez yanıt vermeyi bıraktı. Uygulama yeniden başladığında bir kez daha denenir.';

  @override
  String get extFaultLoadFailed => 'Yüklenemiyor';

  @override
  String extFaultLoadFailedWhy(String words) {
    return 'Yüklenemiyor: $words';
  }

  @override
  String get playerPipRowOn =>
      'Uygulamadan çıktığınızda video küçük bir pencerede devam eder';

  @override
  String get playerPictureInPicture => 'Pencere içinde pencere';

  @override
  String get playerInPictureInPicture =>
      'Pencere içinde pencere olarak oynatılıyor';

  @override
  String get playerBringPictureBack => 'Görüntüyü geri getir';

  @override
  String playerSpokenLeft(String time, String length) {
    return '$time kaldı, toplam $length';
  }

  @override
  String get playerShowTimeLeft => 'Kalan süreyi göster';

  @override
  String get playerShowTimePlayed => 'Geçen süreyi göster';

  @override
  String get playerAutoplayNextTitle => 'Sonraki bölümü oynat';

  @override
  String get playerAutoplayNextOn =>
      'Bir bölüm bitince sonraki kendiliğinden başlar';

  @override
  String get playerAutoplayNextOff =>
      'Sonraki bölüm önerilir, kendiliğinden başlamaz';

  @override
  String get settingsSkipFillerLine =>
      'Animelerde filler ve özet bölümlerini atlar';

  @override
  String get playerBufferLength => 'Arabellek süresi';

  @override
  String playerBufferLengthUpTo(int minutes) {
    return 'En çok $minutes dk';
  }

  @override
  String get playerBufferLengthNote =>
      'Uzun bir arabellek, gidip gelen bağlantılarda takılmayı önler. Sınırı bellek (RAM) belirler: Görüntü ne kadar iyiyse o kadar az dakika sığar.';

  @override
  String playerBufferLengthUpToHls(int minutes) {
    return 'En çok $minutes dk, HLS videolarda en çok 2 dk';
  }

  @override
  String get playerDecoder => 'Dekoder';

  @override
  String get playerDecoderAutoLine => 'Bu cihaza uygun olan';

  @override
  String get playerDecoderDeviceFirst => 'Önce cihaz';

  @override
  String get playerDecoderDeviceFirstLine =>
      'Cihazın çözemediğini uygulama çözer';

  @override
  String get playerDecoderAppFirst => 'Önce uygulama';

  @override
  String get playerDecoderAppFirstLine =>
      'Görüntü bozuksa deneyin. Daha fazla güç harcar';

  @override
  String get playerDecoderDeviceOnly => 'Yalnızca cihaz';

  @override
  String get playerDecoderDeviceOnlyLine => 'Cihazın çözemediği oynatılmaz';

  @override
  String get playerDecoderAppSound => 'Görüntü cihazdan, ses uygulamadan';

  @override
  String get playerDecoderAppSoundLine => 'Ses yoksa veya kesiliyorsa deneyin';

  @override
  String get playerDecoderDeviceSound => 'Görüntü cihazdan, ses önce cihazdan';

  @override
  String get playerDecoderDeviceSoundLine =>
      'Uygulama yalnızca cihazın çözemediği sesi çözer';

  @override
  String get playerDecoderSwitchOn =>
      'Videoları ekran kartı çözer, bu da güç tasarrufu sağlar';

  @override
  String get playerDecoderSwitchOff =>
      'Videoları işlemci çözer. Görüntü bozuksa işe yarayabilir';

  @override
  String get playerNightMode => 'Gece modu';

  @override
  String get playerNightModeLine =>
      'Kısık sesleri yükseltir, gürültülü sahneleri kısar';

  @override
  String get playerNightModeNotHls =>
      'Kısık sesleri yükseltir, gürültülü sahneleri kısar, ancak HLS videolarda çalışmaz';

  @override
  String get playerPassthrough => 'Doğrudan ses aktarımı';

  @override
  String get playerPassthroughAutoLine =>
      'TV veya alıcı destekliyorsa Dolby gibi orijinal ses doğrudan aktarılır';

  @override
  String get playerPassthroughOffLine =>
      'Sesi bu cihaz çözer. Hiç ses duymuyorsanız deneyin';

  @override
  String get playerPassthroughNightMode => 'Gece modu açıkken kullanılmaz';

  @override
  String get playerPassthroughAppSound => 'Sesi uygulama çözerken kullanılmaz';

  @override
  String get playerAdvanced => 'Gelişmiş';

  @override
  String get playerToneMapping => 'Ton eşleme';

  @override
  String get playerToneMappingNote =>
      'HDR bir videonun HDR olmayan ekranda nasıl görüneceği. Filmler çok karanlık veya çok soluksa başka birini deneyin.';

  @override
  String get playerDeinterlace => 'Geçmeli taramayı giderme';

  @override
  String get playerDeinterlaceNote =>
      'TV kayıtlarında bir şey hareket ettiğinde görünen ince çizgileri giderir.';

  @override
  String get playerBackgroundAudio => 'Arka planda oynatmaya devam et';

  @override
  String get playerBackgroundAudioLine =>
      'Başka bir uygulama açtığınızda veya ekranı kapattığınızda videonun sesi devam eder';

  @override
  String get settingsCrashNotice => 'SkyStream aniden kapandı.';

  @override
  String settingsCrashNoticeWay(String settings, String section, String page) {
    return 'Rapor kaydı için: $settings › $section › $page.';
  }

  @override
  String get settingsCrashNoticeShare => 'Raporu paylaş';

  @override
  String get settingsCrashNoticeSave => 'Raporu kaydet…';

  @override
  String get settingsResetAlso =>
      'İndirmeleriniz kalır; takip ve debrid hizmetlerindeki oturum bilgileriniz de kalır. Altyazı hesapları ve kendi API anahtarlarınız uygulamadan kaldırılır.';

  @override
  String get settingsResetConfirm => 'Sıfırla';

  @override
  String get settingsResetClearing => 'Temizleniyor…';

  @override
  String get settingsResetDone => 'Ayarlar, yer imleri ve geçmiş temizlendi.';

  @override
  String get settingsResetRefused =>
      'Sıfırlanamadı. Hiçbir şey değiştirilmedi.';

  @override
  String get settingsResetNeedsRoom => 'Biraz boş alan gerekebilir.';

  @override
  String get settingsResetPartly => 'Bazı veriler temizlenemedi.';

  @override
  String get settingsResetAgain =>
      'SkyStream\'i yeniden başlatıp tekrar deneyin. Biraz boş alan gerekebilir.';

  @override
  String get settingsFactoryStays =>
      'Tamamlanan indirmeler bu cihazda kalır, ancak SkyStream artık onları listelemez. İşlem bitince SkyStream kapanır. Sıfırdan başlamak için yeniden açın.';

  @override
  String get settingsFactorySure => 'Bunun geri alınamayacağını anlıyorum';

  @override
  String get settingsFactoryStopped =>
      'Sıfırlama durdu. Yarım kalan indirmeler silinmiş olabilir, diğer her şey olduğu gibi duruyor. Biraz yer açıp tekrar deneyin.';

  @override
  String get settingsFactoryDownloads => 'Yarım kalan indirmeler silinemedi.';

  @override
  String get settingsFactoryDownloadsOff =>
      'İndirmeler, SkyStream\'i yeniden başlattığınızda tekrar çalışır.';

  @override
  String get settingsFactorySignIns =>
      'Oturum bilgileriniz silinemedi: Sistemin parola kasası kilitli veya yanıt vermiyor.';

  @override
  String get settingsFactoryRest => 'Kalanları sil';

  @override
  String get settingsFactoryRefused =>
      'Android, SkyStream\'in verilerini silmesine izin vermedi. Bunu Android ayarlarındaki SkyStream sayfasından yapabilirsiniz: Depolama, ardından Verileri temizle.';

  @override
  String get settingsFactoryOpenSettings => 'Android ayarları';

  @override
  String get settingsFactoryDone =>
      'Tamamlandı. Sıfırdan başlamak için SkyStream\'i yeniden açın.';

  @override
  String get settingsFactoryUnfinished =>
      'SkyStream bazı dosyaları henüz silemedi. Başka bir uygulama bir dosyayı hâlâ açık tutuyor olabilir.';

  @override
  String get settingsResetOnly => 'Ayarları sıfırla';

  @override
  String get settingsResetOnlyLine =>
      'Ayarlarınız varsayılana döner ve onlarla birlikte kaydedilen oturum bilgileri kaldırılır. Diğer her şey kalır.';

  @override
  String get settingsSearch => 'Ayarlarda ara';

  @override
  String get settingsLogs => 'Günlükler';

  @override
  String get settingsLogsNote =>
      'Uygulamanın son yaptıkları, en yenisi en üstte. Raporda ayrıca son çökmeler ve cihaz bilgisi de bulunur. İçinde başlıklar, siteler ve klasör adları geçebilir; parolalar ve anahtarlar çıkarılır.';

  @override
  String get settingsLogsEmpty => 'Günlükte henüz bir şey yok.';

  @override
  String get settingsReportSaveAs => 'Kaydet…';

  @override
  String get settingsReportSave => 'Raporu kaydet';

  @override
  String get settingsReportSaveLine =>
      'Metin dosyası olarak Download/Skystream klasörüne';

  @override
  String settingsReportSaved(String file) {
    return 'Kaydedildi: $file';
  }

  @override
  String get settingsReportFailed => 'Rapor yazılamadı.';

  @override
  String get settingsReportNotAllowed =>
      'SkyStream\'in buraya dosya yazma izni yok. Cihazın ayarlarından izin verin.';

  @override
  String settingsLicenceCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count lisans',
      one: '$count lisans',
    );
    return '$_temp0';
  }

  @override
  String get settingsPoweredByFlutter => 'Flutter ile geliştirildi';

  @override
  String get settingsLicencesUnread => 'Lisanslar okunamadı.';

  @override
  String get settingsStorage => 'Depolama ve sıfırlama';

  @override
  String get settingsCacheNotCleared => 'Önbelleğin bir kısmı temizlenemedi.';

  @override
  String updateYouHave(String version) {
    return 'Sizdeki sürüm: $version';
  }

  @override
  String get updateWhatsNew => 'Yenilikler';

  @override
  String get updateHide => 'Gizle';

  @override
  String get updateHideLine => 'Geri tuşu bunu gizler. İndirme devam eder.';

  @override
  String updateReady(String version) {
    return 'SkyStream $version kurulmaya hazır.';
  }

  @override
  String updateReadyWay(String settings, String about) {
    return 'Şuradan kurun: $settings › $about.';
  }

  @override
  String get updateNotAllowed =>
      'SkyStream\'in henüz uygulama kurma izni yok. İzin verip tekrar deneyin.';

  @override
  String get updateNotOpened => 'Yükleyici açılmadı. Tekrar deneyin.';

  @override
  String get updateGone => 'İndirilen dosya artık yok. Yeniden indirin.';

  @override
  String get updateStopped => 'İndirme durdu. Tekrar deneyin.';

  @override
  String get updateNoNetwork => 'Güncelleme indirilemedi: Ağ bağlantısı yok.';

  @override
  String get updateDamaged => 'Dosya bozuk geldi. Tekrar deneyin.';

  @override
  String updateNoRoom(String size) {
    return 'Yeterli yer yok: Güncelleme için $size gerekiyor.';
  }

  @override
  String get updateNoFile => 'Bu sürümde cihazınıza uygun bir dosya yok.';

  @override
  String get updateOpenPage => 'Sürüm sayfasını aç';

  @override
  String updateUpToDate(String when) {
    return 'Güncel · son kontrol: $when';
  }

  @override
  String updateIsAvailable(String version) {
    return 'SkyStream $version mevcut';
  }

  @override
  String updateComing(String percent) {
    return 'İndiriliyor · $percent';
  }

  @override
  String get updateReadyLine => 'Kurulmaya hazır';

  @override
  String get updateChecking => 'Kontrol ediliyor…';

  @override
  String get updateNeverChecked => 'Henüz kontrol edilmedi';

  @override
  String get updateCheckNoNetwork => 'Kontrol edilemedi: Ağ bağlantısı yok';

  @override
  String get updateCheckNoAnswer => 'Kontrol edilemedi: GitHub yanıt vermedi';

  @override
  String get updateCheckTooMany =>
      'Kontrol edilemedi: Çok fazla istek var. Daha sonra tekrar deneyin.';

  @override
  String get updateCheckUnread =>
      'Kontrol edilemedi: GitHub\'ın yanıtı okunamadı';

  @override
  String get providersAllOff => 'Sağlayıcılarınız kapalı';

  @override
  String get providersAllOffBody => 'Eklentiler\'den birini etkinleştirin.';

  @override
  String get playerKeepRunningChannel => 'Başka oynatıcıda torrentler';

  @override
  String get playerKeepRunningTitle => 'SkyStream çalışmaya devam ediyor';

  @override
  String get playerKeepRunningText =>
      'Diğer oynatıcı videoyu buradan alıyor. Durdur düğmesi onu orada da durdurur.';

  @override
  String get playerKeepRunningStop => 'Durdur';

  @override
  String extFaultOtherSystem(String what, String system, String page) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'Bu bir $system eklentisi. Şuradan ekleyin: $page.',
      'other': 'Bu bir $system deposu. Şuradan ekleyin: $page.',
    });
    return '$_temp0';
  }

  @override
  String get extHubChecking => 'Kontrol ediliyor…';

  @override
  String extHubCheckingOf(int done, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: 'Depo $done / $total kontrol ediliyor…',
      one: '$total depo kontrol ediliyor…',
    );
    return '$_temp0';
  }

  @override
  String extHubUpdating(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sağlayıcı güncelleniyor…',
      one: '$count sağlayıcı güncelleniyor…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOffline => 'Çevrimdışı · kurulu olanlar çalışır';

  @override
  String extHubAttention(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tanesi ilginizi bekliyor',
      one: '$count tanesi ilginizi bekliyor',
    );
    return '$_temp0';
  }

  @override
  String extHubNotCheckedOne(String name) {
    return '$name kontrol edilemedi';
  }

  @override
  String extHubNotCheckedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count depo kontrol edilemedi',
      one: '$count depo kontrol edilemedi',
    );
    return '$_temp0';
  }

  @override
  String extHubUpdated(int count) {
    return '$count güncellendi';
  }

  @override
  String get extHubUpToDate => 'Güncel';

  @override
  String get extHubAutomatic => 'Sağlayıcılar otomatik güncellenir';

  @override
  String get extNotChecked => 'Henüz kontrol edilmedi';

  @override
  String extChecked(String when) {
    return 'son kontrol: $when';
  }

  @override
  String get extAgoNow => 'az önce';

  @override
  String extAgoMinutes(int count) {
    return '$count dk önce';
  }

  @override
  String extAgoHours(int count) {
    return '$count sa önce';
  }

  @override
  String extAgoDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count gün önce',
      one: '$count gün önce',
    );
    return '$_temp0';
  }

  @override
  String get extRowInstalling => 'Kuruluyor…';

  @override
  String extRowUpdatingTo(String version) {
    return '$version sürümüne güncelleniyor…';
  }

  @override
  String get extRowUpdating => 'Güncelleniyor…';

  @override
  String get extRowRemoving => 'Kaldırılıyor…';

  @override
  String get extRowLoading => 'Yükleniyor…';

  @override
  String get extRowInstallFailed => 'Kurulamadı';

  @override
  String extRowUpdateFailedTo(String version) {
    return '$version sürümüne güncellenemedi';
  }

  @override
  String get extRowUpdateFailed => 'Güncellenemedi';

  @override
  String get extRowRemoveFailed => 'Kaldırılamadı';

  @override
  String extRowUpdatedTo(String version) {
    return '$version sürümüne güncellendi';
  }

  @override
  String get extRowUpdated => 'Güncellendi';

  @override
  String get extRowRemoved => 'Kaldırıldı';

  @override
  String extRowNewer(String version) {
    return '$version sürümü mevcut';
  }

  @override
  String extCheckRunning(String host) {
    return '$host doğrulanıyor…';
  }

  @override
  String extCheckUnreachable(String host) {
    return '$host adresine ulaşılamadı';
  }

  @override
  String extCheckBlocked(String host) {
    return '$host bu uygulamayı engelliyor';
  }

  @override
  String extCheckElsewhere(String host) {
    return '$host başka bir siteye yönlendiriyor';
  }

  @override
  String extCheckNotCleared(String host) {
    return '$host hâlâ doğrulama istiyor';
  }

  @override
  String get extCheckOutdated =>
      'Daha yeni bir Android System WebView gerekiyor';

  @override
  String extCheckRefused(String host) {
    return '$host bu uygulamayı hâlâ reddediyor';
  }

  @override
  String extCheckKeepsAsking(String host) {
    return '$host sürekli doğrulama istiyor';
  }

  @override
  String get extInstallCopy => 'Bu kopyayı kur';

  @override
  String extInstallNamed(String name) {
    return '$name eklentisini kur';
  }

  @override
  String extInstallCopyNamed(String name) {
    return '$name eklentisinin bu kopyasını kur';
  }

  @override
  String get extNotInAnyRepository => 'Hiçbir depoda yok';

  @override
  String get extBadgeDown => 'Çalışmıyor';

  @override
  String get extBadgeSlow => 'Yavaş';

  @override
  String get extBadgeBeta => 'Beta';

  @override
  String get extBadgeNew => 'Yeni';

  @override
  String extCountProviders(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString sağlayıcı',
      one: '$countString sağlayıcı',
    );
    return '$_temp0';
  }

  @override
  String extCountInstalled(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString kurulu';
  }

  @override
  String extCountNew(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString yeni';
  }

  @override
  String get extRepoEmpty => 'Listesi boş';

  @override
  String get extRepoFailed => 'Yüklenemedi';

  @override
  String extRepoFrom(String name) {
    return '$name koleksiyonundan';
  }

  @override
  String extCollectionFollows(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString depoyu takip ediyor',
      one: '$countString depoyu takip ediyor',
    );
    return '$_temp0';
  }

  @override
  String get extSectionListed => 'Depolarda';

  @override
  String extSearchHint(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString sağlayıcıda ara',
      one: '$countString sağlayıcıda ara',
      zero: 'Sağlayıcı ara',
    );
    return '$_temp0';
  }

  @override
  String extNoMatch(String query) {
    return '“$query” ile eşleşen sağlayıcı yok';
  }

  @override
  String get extNothingInstalled =>
      'Henüz kurulu bir şey yok. Sağlayıcı kurmak için aşağıdan bir depo açın.';

  @override
  String get extFirstRunTitle => 'Sağlayıcı edinmek için bir depo ekleyin';

  @override
  String get extFirstRunBody =>
      'Depolar, kurabileceğiniz sağlayıcıları listeler. Bir adres yapıştırın veya bir kod yazın.';

  @override
  String get extAddRepository => 'Depo ekle';

  @override
  String get refreshRepository => 'Yenile';

  @override
  String extensionSystemOff(String system) {
    return '$system kapalı';
  }

  @override
  String extFormSubtitle(String version) {
    return 'Ayarlar · sürüm $version';
  }

  @override
  String get extFormProviders => 'Sağlayıcılar';

  @override
  String get extFormNoneOn => 'Sağlayıcılarının hiçbiri açık değil';

  @override
  String get extFormAddress => 'Web sitesi adresi';

  @override
  String get extFormAddressOwn => 'Eklentinin kendi adresi';

  @override
  String get extFormAddressOther => 'Başka bir adres…';

  @override
  String get extFormNothing => 'Burada ayarlanacak bir şey yok.';

  @override
  String get extFormSwitchOn => 'Tüm ayarlarını görmek için etkinleştirin.';

  @override
  String get extFormNotRunning => 'Eklenti şu anda çalışmıyor';

  @override
  String get extFormReading => 'Ayarları okunuyor…';

  @override
  String extFormMissing(String reason) {
    return 'Bazı ayarları eksik olabilir: $reason';
  }

  @override
  String get extFormDiscardTitle => 'Değişiklikler kaydedilmeden çıkılsın mı?';

  @override
  String get extFormDiscard => 'Kaydetmeden çık';

  @override
  String get extFormKeepEditing => 'Düzenlemeye devam et';

  @override
  String get extFormNotSaved =>
      'Kaydedilemedi. Yaptığınız değişiklikler hâlâ burada. Tekrar deneyin.';

  @override
  String get extFormNoRoom =>
      'Kaydedilemedi: Bu cihazda yer kalmadı. Yaptığınız değişiklikler hâlâ burada. Biraz yer açıp yeniden kaydedin.';

  @override
  String get extFormSaved => 'Ayarlar kaydedildi';

  @override
  String extFormProvidersOff(int off, int all) {
    String _temp0 = intl.Intl.pluralLogic(
      off,
      locale: localeName,
      other: '$all sağlayıcıdan $off tanesi kapalı',
      one: '$all sağlayıcıdan $off tanesi kapalı',
    );
    return '$_temp0';
  }

  @override
  String extSwapUnknown(String version, String repoName) {
    return 'Sizdeki kopyanın yerine $repoName deposundaki $version sürümü kurulur ve bundan sonra güncellemeleri yalnızca $repoName deposundan gelir.';
  }

  @override
  String extSwapKeeps(String repoName) {
    return 'Bu eklentide yaptığınız ayarlar, parolalar dahil, şimdiki kopyada kalır ve o kopyaya dönerseniz geri gelir. Yeni kopya sıfırdan başlar. Yalnızca $repoName deposuna güveniyorsanız kurun.';
  }

  @override
  String playerGoOnFrom(String time) {
    return '$time konumundan devam et';
  }

  @override
  String playerGoOnFromOtherDevice(String time) {
    return '$time konumundan, başka bir cihazda bıraktığınız yerden devam et';
  }

  @override
  String extInstallFrom(String name) {
    return '$name deposundan kur';
  }

  @override
  String get extDetailUpdatesFrom => 'Güncellendiği depo';

  @override
  String get extDetailAlsoIn => 'Diğer depolar';

  @override
  String extDetailVersionNewer(String version, String newer) {
    return '$version ($newer mevcut)';
  }

  @override
  String get extDetailAuthors => 'Yazarlar';

  @override
  String get extDetailLanguages => 'Diller';

  @override
  String get extDetailTypes => 'İçerik türleri';

  @override
  String get extDetailSize => 'Boyut';

  @override
  String get extDetailPackage => 'Paket kimliği';

  @override
  String get extDetailUnlisted =>
      'Çalışmaya devam eder, ancak artık güncelleme almaz';

  @override
  String extDetailUndo(String name) {
    return 'Geri almak için $name deposundan yeniden kurun';
  }

  @override
  String extRemoveBody(String name) {
    return '$name ile eklenen yer imleri kalır. Bu eklentide yaptığınız ayarlar, parolalar dahil, siz silene kadar bu cihazda kalır.';
  }

  @override
  String get extForget => 'Ayarlarını sil';

  @override
  String extForgetTitle(String name) {
    return '$name eklentisinin ayarları silinsin mi?';
  }

  @override
  String get extForgetBody =>
      'Bu eklentinin bu cihazda sakladığı her şey, parolalar dahil, silinir. Yeniden kurarsanız sıfırdan başlar.';

  @override
  String extForgotten(String name) {
    return '$name eklentisinin ayarları silindi';
  }

  @override
  String extToastInstalled(String name) {
    return '$name kuruldu';
  }

  @override
  String extToastUpdated(String name) {
    return '$name güncellendi';
  }

  @override
  String extToastInstallFailed(String name) {
    return '$name kurulamadı';
  }

  @override
  String extToastUpdateFailed(String name) {
    return '$name güncellenemedi';
  }

  @override
  String extToastRemoveFailed(String name) {
    return '$name kaldırılamadı';
  }

  @override
  String extRemoveRepoGoes(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Depo ve ondan kurulan $countString sağlayıcı kaldırılır.',
      one: 'Depo ve ondan kurulan $countString sağlayıcı kaldırılır.',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveRepoOnly => 'Depo kaldırılır.';

  @override
  String get extRemoveRepoNothing => 'Ondan kurulmuş bir şey yok.';

  @override
  String extRemoveRepoMoves(int count, String name) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$countString sağlayıcı kalır ve güncellemelerini $name deposundan alır.',
      one:
          '$countString sağlayıcı kalır ve güncellemelerini $name deposundan alır.',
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
      other: '$countString sağlayıcı kalır, ancak artık güncelleme almaz.',
      one: '$countString sağlayıcı kalır, ancak artık güncelleme almaz.',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveRepoSettings =>
      'Kaldırılanların ayarları, parolalar dahil, bu cihazda kalır.';

  @override
  String extRemoveRepoUnfollows(String name) {
    return '$name koleksiyonunun takibi bırakılır.';
  }

  @override
  String get extRemoveRepoChanged => 'Bu arada bir şeyler değişti.';

  @override
  String extSwapRemoved(String version, String repoName) {
    return '$repoName deposundaki $version sürümü kurulur ve bundan sonra güncellemeleri yalnızca $repoName deposundan gelir.';
  }

  @override
  String extSwapLeft(String repoName) {
    return 'Kaldırılan kopyanın bu cihazda bıraktıkları, parolalar dahil, o kopyaya ait kalır ve yeni kopya bunları okuyamaz. Yalnızca $repoName deposuna güveniyorsanız kurun.';
  }

  @override
  String get debrid => 'Debrid';

  @override
  String get debridAbout =>
      'Torrentleri debrid hizmetiniz üzerinden doğrudan bağlantı olarak oynatır.';

  @override
  String get debridNotPremium => 'Premium hesap değil';

  @override
  String debridCodeRefused(String service) {
    return '$service kodu artık kabul etmiyor';
  }

  @override
  String get debridCodeUnread => 'Kaydedilen kod şu anda okunamıyor';

  @override
  String get debridStoreUnread => 'Korumalı depolama alanı şu anda okunamıyor';

  @override
  String get debridService => 'Hizmet';

  @override
  String get debridCode => 'Kod';

  @override
  String get debridShowCode => 'Kodu göster';

  @override
  String debridCodeFrom(String page) {
    return 'Şuradan kopyalayın: $page.';
  }

  @override
  String debridCodeNeeded(String service) {
    return '$service kodunuzu girin.';
  }

  @override
  String debridCodeNeededUnread(String service) {
    return '$service kodunuzu girin. Daha önce kaydedilmiş bir kod şu anda okunamıyor.';
  }

  @override
  String get debridCodeSaved => 'Kayıtlı bir kod var.';

  @override
  String get debridReplace => 'Değiştir';

  @override
  String debridCodeWrong(String service) {
    return '$service bu kodun yanlış olduğunu söylüyor. Hesap sayfanızdan yeniden kopyalayın.';
  }

  @override
  String debridNoAnswer(String service) {
    return '$service zamanında yanıt vermedi.';
  }

  @override
  String get debridOffline => 'Çevrimdışı görünüyorsunuz.';

  @override
  String debridTrouble(String service) {
    return '$service şu anda sorun yaşıyor.';
  }

  @override
  String debridTooMany(String service) {
    return '$service çok fazla istek aldı. Bir dakika bekleyin.';
  }

  @override
  String debridBlocked(String service) {
    return '$service bu ağı reddediyor. Nedeni bir VPN veya internet sağlayıcınız olabilir.';
  }

  @override
  String debridLocked(String service) {
    return '$service bu hesabı kilitledi.';
  }

  @override
  String debridSays(String service, String message) {
    return '$service yanıtı: $message';
  }

  @override
  String debridAnswerUnread(String service) {
    return '$service, SkyStream\'in okuyamadığı bir yanıt verdi. Daha sonra tekrar deneyin.';
  }

  @override
  String get debridNotSaved => 'Kod kaydedilemedi. Disk dolu mu?';

  @override
  String get debridNotDeleted => 'Kod silinemedi. Disk dolu mu?';

  @override
  String get debridCodeUnreadNote =>
      'Kaydedilen kod şu anda okunamıyor. Okunana kadar debrid kapalı kalır.';

  @override
  String get debridStoreUnreadNote =>
      'Korumalı depolama alanı şu anda okunamıyor. Orada kayıtlı bir kod varsa, alan okunana kadar çalışmaz.';

  @override
  String get debridDisconnectBody =>
      'Kaydedilen kod silinir. Yeniden bağlanmak için kodu tekrar girmeniz gerekir.';

  @override
  String get libraryReasonDebridSignIn => 'Debrid hizmetinizde oturum açın';

  @override
  String get libraryReasonDebridAccount =>
      'Debrid hesabınız şu anda daha fazlasını kabul etmiyor';

  @override
  String get libraryReasonDebridFetch => 'Debrid hizmetiniz bunu indiremedi';

  @override
  String get libraryDebridFetches => 'Debrid hizmetiniz bunu indiriyor';

  @override
  String get libraryNoticeOpen => 'Devam etmek için SkyStream\'i açın.';

  @override
  String libraryNoticeCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString indirme',
      one: '$countString indirme',
    );
    return '$_temp0';
  }

  @override
  String libraryNoticeFinishedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count indirme tamamlandı',
      one: '$count indirme tamamlandı',
    );
    return '$_temp0';
  }

  @override
  String libraryNoticeStoppedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count indirme durdu',
      one: '$count indirme durdu',
    );
    return '$_temp0';
  }

  @override
  String get libraryNoticeNoMemory =>
      'Bu cihazda bellek (RAM) boşalana kadar bekleniyor';

  @override
  String extInstallAll(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Tümünü kur ($countString)';
  }

  @override
  String get extAllInstalled => 'Tümü kurulu';

  @override
  String get extStop => 'Durdur';

  @override
  String extInstallingOf(int at, int total) {
    final intl.NumberFormat atNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String atString = atNumberFormat.format(at);
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return 'Kuruluyor: $atString / $totalString…';
  }

  @override
  String extCountFailed(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString başarısız';
  }

  @override
  String get extInstallStopped => 'Durduruldu';

  @override
  String extCountElsewhere(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString tanesi başka bir depodan',
      one: '$countString tanesi başka bir depodan',
    );
    return '$_temp0';
  }

  @override
  String extInstalledFrom(String name) {
    return '$name deposundan kuruldu';
  }

  @override
  String get extStopFollowing => 'Takibi bırak';

  @override
  String extStopFollowingAsk(String name) {
    return '$name koleksiyonunun takibi bırakılsın mı?';
  }

  @override
  String get extStopFollowingBody =>
      'Getirdiği depolar, eklentileriyle birlikte kalır. Listelediği yeni depolar artık eklenmez.';

  @override
  String get extCollectionBrought => 'Getirdiği depolar';

  @override
  String extCollectionMissing(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Listelediği diğer $count depo burada değil.',
      one: 'Listelediği diğer $count depo burada değil.',
    );
    return '$_temp0';
  }

  @override
  String get extCollectionBroughtNone => 'Depolarının hiçbiri burada değil.';

  @override
  String get extAddHelp => 'Bir adres yapıştırın veya bir kod yazın.';

  @override
  String get extAddField => 'Depo adresi veya kodu';

  @override
  String get extAddPaste => 'Yapıştır';

  @override
  String get extAddNothingToPaste => 'Yapıştırılacak metin yok';

  @override
  String get extAddAdd => 'Ekle';

  @override
  String get extAddAdding => 'Ekleniyor…';

  @override
  String extAddReading(int done, int total) {
    return '$done / $total depo…';
  }

  @override
  String extAddOpenPage(String page) {
    return '$page sayfasını aç';
  }

  @override
  String extAddAdded(String name, String what) {
    return '$name eklendi · $what';
  }

  @override
  String extAddAddedNamed(String name) {
    return '$name eklendi';
  }

  @override
  String extAddFollowed(int count, String name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$name koleksiyonundan $count depo eklendi',
      one: '$name koleksiyonundan $count depo eklendi',
    );
    return '$_temp0';
  }

  @override
  String extAddFollowedSome(int count, int total, String name) {
    return '$name koleksiyonundaki $total depodan $count tanesi eklendi';
  }

  @override
  String extAddAlready(String name) {
    return 'Zaten eklenmiş · $name';
  }

  @override
  String get extSettingsNeedsAttention => 'Ayarlar, ilginizi bekliyor';

  @override
  String extNewsUpdatedOne(String name) {
    return '$name güncellendi';
  }

  @override
  String extNewsUpdatedTwo(String first, String second) {
    return '$first ve $second güncellendi';
  }

  @override
  String extNewsUpdated(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sağlayıcı güncellendi',
      one: '$count sağlayıcı güncellendi',
    );
    return '$_temp0';
  }

  @override
  String extNewsFreshOne(String name) {
    return 'Yeni sağlayıcı: $name';
  }

  @override
  String extNewsFreshTwo(String first, String second) {
    return 'Yeni sağlayıcılar: $first ve $second';
  }

  @override
  String extNewsFresh(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count yeni sağlayıcı',
      one: '$count yeni sağlayıcı',
    );
    return '$_temp0';
  }

  @override
  String extNewsUpdatedExtensions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count eklenti güncellendi',
      one: '$count eklenti güncellendi',
    );
    return '$_temp0';
  }

  @override
  String extNewsFreshOneExtension(String name) {
    return 'Yeni eklenti: $name';
  }

  @override
  String extNewsFreshTwoExtensions(String first, String second) {
    return 'Yeni eklentiler: $first ve $second';
  }

  @override
  String extNewsFreshExtensions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count yeni eklenti',
      one: '$count yeni eklenti',
    );
    return '$_temp0';
  }

  @override
  String extSwapMayKeep(String repoName) {
    return 'Bu eklentinin ayarlarının hangi depoya ait olduğu bilinmiyor; bu yüzden yeni kopya bunları, parolalar dahil, okuyabilir. Yalnızca $repoName deposuna güveniyorsanız kurun.';
  }

  @override
  String extSwapGets(String repoName) {
    return 'Bu eklentide yaptığınız ayarlar, parolalar dahil, $repoName deposundaki kopya içindi; bu yüzden yeni kopyaya geçer. Yalnızca $repoName deposuna güveniyorsanız kurun.';
  }

  @override
  String extSwapKeepsFor(String source, String repoName) {
    return 'Bu eklentide yaptığınız ayarlar, parolalar dahil, $source deposundaki kopya için saklanır. Yeni kopya bunları okuyamaz. Yalnızca $repoName deposuna güveniyorsanız kurun.';
  }

  @override
  String extSwapGoesBack(String repoName) {
    return 'Bu eklentide yaptığınız ayarlar, parolalar dahil, şimdiki kopyada kalır. Yeni kopya, $repoName deposundan kurulu olduğu zamanki ayarlarınızı geri alır. Yalnızca $repoName deposuna güveniyorsanız kurun.';
  }

  @override
  String extKeptFrom(String source) {
    return '$source deposundaki kopyadan kalan ayarları saklanıyor. Bu kopya onları okuyamaz.';
  }

  @override
  String get extKeptOld =>
      'Önceki ayarları saklanıyor, ancak hangi depoya ait oldukları bilinmiyor. Bu kopya onları okuyamaz.';

  @override
  String get extKeptUse => 'Burada kullan';

  @override
  String extKeptUseFrom(String source) {
    return '$source deposundaki ayarlarını kullan';
  }

  @override
  String get extKeptUseOld => 'Önceki ayarlarını kullan';

  @override
  String extKeptTitle(String name) {
    return '$name eklentisinin bu ayarları burada kullanılsın mı?';
  }

  @override
  String extKeptBody(String name, String source, String repoName) {
    return 'Kullanırsanız $name eklentisinin bu kopyası, $source deposu için yaptığınız ayarları, parolalar dahil, okuyabilir; bu kopyada yaptığınız ayarlar ise silinir. Bunu yalnızca $repoName deposuna güveniyorsanız yapın.';
  }

  @override
  String extKeptBodyOld(String name, String repoName) {
    return 'Bu ayarların hangi depoya ait olduğu bilinmiyor. Kullanırsanız $name eklentisinin bu kopyası onları, parolalar dahil, okuyabilir; bu kopyada yaptığınız ayarlar ise silinir. Bunu yalnızca $repoName deposuna güveniyorsanız yapın.';
  }

  @override
  String extKeptUsed(String name) {
    return '$name artık bunları kullanıyor';
  }

  @override
  String get titleChannelDetails => 'Kanal Detayları';

  @override
  String playerQualityLowered(String quality, String better) {
    return 'Şimdi $quality. $better bu cihaz için çok ağır.';
  }

  @override
  String get titleDownloadByDebrid => 'Bunu debrid hizmetiniz indirir';

  @override
  String get titleDownloadAllByDebrid =>
      'Bu bölümleri debrid hizmetiniz indirir';

  @override
  String titleDebridRefused(String service) {
    return '$service kodu reddediyor';
  }

  @override
  String titleDebridRefusedWay(
    String settings,
    String accounts,
    String debrid,
  ) {
    return 'Kodu yeniden girin: $settings › $accounts › $debrid.';
  }

  @override
  String extRowMoved(String name) {
    return 'Artık $name deposundan güncelleniyor';
  }

  @override
  String get extAboutProvider => 'Bu sağlayıcı hakkında';

  @override
  String extHubPaused(String system) {
    return '$system kapalıyken güncellemeler duraklatılır';
  }

  @override
  String get extNuvioSwitch => 'Nuvio scraper\'ları';

  @override
  String get extNuvioOn =>
      'Diğer eklentilerinizin yanında filmler ve diziler için kaynak bulur.';

  @override
  String get extNuvioOff =>
      'Kapalı: Hiçbir scraper\'da kaynak aranmaz. Hiçbir şey kaldırılmaz.';

  @override
  String get extLeftForgetOne => 'Ayarlarını sil';

  @override
  String get extLeftForget => 'Ayarlarını sil';

  @override
  String extLeftBehind(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString sağlayıcının ayarları duruyor',
      one: '$countString sağlayıcının ayarları duruyor',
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
      other: '$countString tanesinin ayarları duruyor',
      one: '$countString tanesinin ayarları duruyor',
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
      other: '$countString sağlayıcının ayarları silinsin mi?',
      one: '$countString sağlayıcının ayarları silinsin mi?',
    );
    return '$_temp0';
  }

  @override
  String get extLeftBody => 'Parolalar da silinir. Bu işlem geri alınamaz.';

  @override
  String extLeftForgotten(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString sağlayıcının ayarları silindi',
      one: '$countString sağlayıcının ayarları silindi',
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
      other: '$countString sağlayıcının ayarları silinemedi',
      one: '$countString sağlayıcının ayarları silinemedi',
    );
    return '$_temp0';
  }

  @override
  String get extLeftNone => 'Silinecek ayar kalmadı';

  @override
  String extHubUpdatingExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString eklenti güncelleniyor…',
      one: '$countString eklenti güncelleniyor…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineExtensions => 'Çevrimdışı · kurulu olanlar çalışır';

  @override
  String get extHubAutomaticExtensions => 'Eklentiler otomatik güncellenir';

  @override
  String extCountExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString eklenti',
      one: '$countString eklenti',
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
      other: '$countString eklentide ara',
      one: '$countString eklentide ara',
      zero: 'Eklenti ara',
    );
    return '$_temp0';
  }

  @override
  String extNoMatchExtensions(String query) {
    return '“$query” ile eşleşen eklenti yok';
  }

  @override
  String get extNothingInstalledExtensions =>
      'Henüz kurulu bir şey yok. Eklenti kurmak için aşağıdan bir depo açın.';

  @override
  String get extFirstRunExtensionsTitle =>
      'Eklenti edinmek için bir depo ekleyin';

  @override
  String get extFirstRunExtensionsBody =>
      'Depolar, kurabileceğiniz eklentileri listeler. Bir adres yapıştırın veya bir kod yazın.';

  @override
  String extRemoveRepoGoesExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Depo ve ondan kurulan $countString eklenti kaldırılır.',
      one: 'Depo ve ondan kurulan $countString eklenti kaldırılır.',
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
      other: '$countString eklenti kalır, ancak artık güncelleme almaz.',
      one: '$countString eklenti kalır, ancak artık güncelleme almaz.',
    );
    return '$_temp0';
  }

  @override
  String get extAboutExtension => 'Bu eklenti hakkında';

  @override
  String get extAboutScraper => 'Bu scraper hakkında';

  @override
  String extRemoveBodyBookmarks(String name) {
    return '$name ile eklenen yer imleri kalır.';
  }

  @override
  String get extAddHelpLink =>
      'Bir adres veya cloudstreamrepo:// bağlantısı yapıştırın ya da bir kod yazın.';

  @override
  String get extAddsRepositories => 'Başka depolar ekler';

  @override
  String extNamesAndMore(String names, int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$names ve $countString tane daha';
  }

  @override
  String extRowNewerPaused(String version, String system) {
    return '$version sürümü hazır. $system etkinleştirilince kurulur.';
  }

  @override
  String extAddedBy(String name) {
    return '$name tarafından eklendi';
  }

  @override
  String extOpenSite(String host) {
    return '$host sitesini aç';
  }

  @override
  String extSupportCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Destek ($countString)';
  }

  @override
  String get extWindowOpening => 'Ayarlar açılıyor…';

  @override
  String get extWindowOpeningMessages => 'Mesajlar açılıyor…';

  @override
  String get extWindowNone => 'Artık bir ayar penceresi yok';

  @override
  String get extWindowNoMessages => 'Artık mesaj yok';

  @override
  String get extWindowNotOpened => 'Penceresi açılamadı';

  @override
  String get extWindowApplying => 'Ayarlar uygulanıyor…';

  @override
  String get extWindowApplied => 'Ayarlar uygulandı';

  @override
  String get extWindowNotApplied =>
      'Kaydedildi, ancak eklenti şu anda yüklenmiyor';

  @override
  String get extWindowStopped => 'Penceresi durdu';

  @override
  String extWhy(String what, String why) {
    return '$what: $why';
  }

  @override
  String get libraryOnlyOneHere =>
      'Bu cihazın belleği (RAM) az, bu yüzden yalnızca bir tane kullanılır';

  @override
  String get extFormPassword => 'Kayıtlı bir parola var';

  @override
  String get extFormPasswordShut =>
      'Kayıtlı bir parola var, ancak şu anda okunamıyor';

  @override
  String get extFormPasswordLost => 'Kayıtlı parola artık okunamıyor';

  @override
  String get extFormPasswordReplace => 'Değiştir';

  @override
  String get extFormPasswordRemove => 'Kaldır';

  @override
  String get extFormPasswordGoes => 'Kaydettiğinizde silinir';

  @override
  String get extFormPasswordEmpty =>
      'Kayıtlı parolayı korumak için bu alanı boş bırakın.';

  @override
  String get extFormNoNumber => 'Bu bir sayı değil';

  @override
  String get extFormNotChosen => 'Seçilmedi';

  @override
  String get extFormDefaults => 'Varsayılanları kullan';

  @override
  String get extFormShut =>
      'Bu cihazın korumalı depolama alanı yanıt vermediği için kayıtlı parola şu anda okunamıyor. Okunana kadar bu scraper çalışmaz.';

  @override
  String get extFormLost =>
      'Kayıtlı ayarlarının bazıları bu cihazda artık okunamıyor. Bunları yeniden girip kaydedene kadar bu scraper çalışmaz.';

  @override
  String get extFormKeyShut =>
      'Kaydedilemedi: Bu cihazın korumalı depolama alanı yanıt vermiyor. Yaptığınız değişiklikler hâlâ burada. Tekrar deneyin veya “Yine de kaydet” düğmesine basın: Bu durumda scraper\'lar için kaydettiğiniz diğer tüm parolaları yeniden girmeniz gerekir.';

  @override
  String get extFormUnread =>
      'Kayıtlı ayarları şu anda okunamıyor. Ayarlar saklanıyor.';

  @override
  String extFormNoFields(String reason) {
    return '$reason. Kayıtlı ayarları saklanıyor.';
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

    return '$countString etkin';
  }

  @override
  String extCountGone(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString kaldırıldı';
  }

  @override
  String get extNotCheckedNow => 'kontrol edilmedi';

  @override
  String extSearchHintScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString scraper\'da ara',
      one: '$countString scraper\'da ara',
      zero: 'Scraper ara',
    );
    return '$_temp0';
  }

  @override
  String extNoMatchScrapers(String query) {
    return '“$query” ile eşleşen scraper yok';
  }

  @override
  String get extNothingOn =>
      'Etkin scraper yok. Etkinleştirmek için aşağıdan bir depo açın.';

  @override
  String get extFirstRunScrapersTitle =>
      'Scraper edinmek için bir depo ekleyin';

  @override
  String get extFirstRunScrapersBody =>
      'Depolar, etkinleştirebileceğiniz scraper\'ları listeler. Bir deponun adresini yapıştırın.';

  @override
  String extHubUpdatingScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString scraper güncelleniyor…',
      one: '$countString scraper güncelleniyor…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineScrapers => 'Çevrimdışı · scraper\'lar aynı kalır';

  @override
  String get extHubAutomaticScrapers => 'Scraper\'lar otomatik güncellenir';

  @override
  String get extTest => 'Test et';

  @override
  String get extTesting => 'Test ediliyor…';

  @override
  String extTestSources(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString kaynak',
      one: '$countString kaynak',
    );
    return '$_temp0';
  }

  @override
  String extTestHeight(String height) {
    return 'en çok ${height}p';
  }

  @override
  String get extTestNone => 'Test başlığı için kaynak yok';

  @override
  String get extTestNoneWhy =>
      'Küçük veya bölgesel bir sitenin scraper\'ında bu başlık olmayabilir';

  @override
  String get extTestFailed => 'Test başarısız oldu';

  @override
  String extTestFailedWhy(String reason) {
    return 'Test başarısız oldu: $reason';
  }

  @override
  String get extPasswordMissing => 'Parolası eksik';

  @override
  String get extPasswordMissingWhy =>
      'Bu cihaz kayıtlı parolayı okuyamıyor. Ayarlarından yeniden girin.';

  @override
  String extLeftOut(String name) {
    return '$name ile birlikte çalışamaz';
  }

  @override
  String get extLeftOutWhy =>
      'İkisinden yalnızca biri etkin olabilir. Bunu kullanmak için diğerinin kapalı olması gerekir';

  @override
  String get extBadgeOffByDefault => 'Varsayılan: kapalı';

  @override
  String get extBadgeLimited => 'Sınırlı';

  @override
  String get extBadgeNotHere => 'Bu cihaz için değil';

  @override
  String get extMarkOffByDefault =>
      'Geliştiricisi, siz etkinleştirene kadar kapalı tutuyor';

  @override
  String get extMarkLimited => 'Geliştiricisi az kaynak bulduğunu söylüyor';

  @override
  String get extMarkNotHere =>
      'Geliştiricisi bunu başka tür cihazlar için yaptı, bu yüzden burada etkinleştirilemiyor';

  @override
  String get extDetailFormats => 'Biçimler';

  @override
  String get extTurnAllOn => 'Tümünü etkinleştir';

  @override
  String get extTurnAllOff => 'Tümünü devre dışı bırak';

  @override
  String extTurnedOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString scraper etkinleştirildi',
      one: '$countString scraper etkinleştirildi',
      zero: 'Tümü zaten etkindi',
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
      other: '$countString scraper devre dışı bırakıldı',
      one: '$countString scraper devre dışı bırakıldı',
      zero: 'Tümü zaten devre dışıydı',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveScrapers =>
      'Scraper\'ları, ayarları ve parolalarıyla birlikte bu cihazdan silinir. Başka bir depodaki bir scraper\'ın da kullandığı ayarlar kalır.';

  @override
  String extRemoveScrapersOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Bu deponun scraper\'larından $countString tanesi etkin.',
      one: 'Bu deponun scraper\'larından $countString tanesi etkin.',
      zero: 'Bu deponun scraper\'larının hiçbiri etkin değil.',
    );
    return '$_temp0';
  }

  @override
  String get extAddHelpAddress =>
      'Bir Nuvio deposunun manifest adresini yapıştırın.';

  @override
  String get extAddFieldAddress => 'Depo adresi';

  @override
  String get libraryFolderLost =>
      'SkyStream\'in kendi dosyalarına kaydedilecek. Uygulama önceki indirme klasörünüzü artık kullanamıyor.';

  @override
  String migrationPartFailed(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'Ayarlarınız aktarılamadı.',
      'secrets': 'Oturum bilgileriniz aktarılamadı.',
      'history': 'İzleme geçmişiniz aktarılamadı.',
      'library': 'Yer imleriniz aktarılamadı.',
      'downloads': 'İndirmeleriniz aktarılamadı.',
      'extensionData': 'Eklentilerinizin kaydettikleri aktarılamadı.',
      'extensions': 'Eklentileriniz aktarılamadı.',
      'other': 'Kütüphanenizin bir kısmı aktarılamadı.',
    });
    return '$_temp0';
  }

  @override
  String get migrationPartHint =>
      'Tekrar deneyin veya bu kısmı atlayın. Bu cihazda kalır.';

  @override
  String migrationStoppedAt(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'Ayarlarınızı aktarırken durdu.',
      'secrets': 'Oturum bilgilerinizi aktarırken durdu.',
      'history': 'İzleme geçmişinizi aktarırken durdu.',
      'library': 'Yer imlerinizi aktarırken durdu.',
      'downloads': 'İndirmelerinizi aktarırken durdu.',
      'extensionData': 'Eklentilerinizin kaydettiklerini aktarırken durdu.',
      'extensions': 'Eklentilerinizi aktarırken durdu.',
      'other': 'Kütüphanenizin bir kısmını aktarırken durdu.',
    });
    return '$_temp0 Tekrar deneyin veya bu kısmı atlayın. Bu cihazda kalır.';
  }

  @override
  String get migrationStoppedAgain =>
      'Tekrar deneyin veya geri kalanı atlayın. Bu cihazda kalır.';

  @override
  String get migrationNoRoom => 'Bu cihazda yer kalmadı.';

  @override
  String get migrationNoRoomHint =>
      'Biraz yer açıp tekrar deneyin. Veya SkyStream\'i şimdi açın: Bir sonraki başlatmada yeniden dener.';

  @override
  String get migrationNoRoomOnly => 'Biraz yer açıp tekrar deneyin.';

  @override
  String get migrationNotRead => 'Kütüphanenizin güncellenmesi tamamlanamadı.';

  @override
  String get migrationNotReadHint =>
      'Tekrar deneyin. Veya SkyStream\'i şimdi açın: Bir sonraki başlatmada yeniden dener.';

  @override
  String get migrationTryAgain => 'Yeniden Dene';

  @override
  String get migrationContinue => 'Bu kısmı atla';

  @override
  String get migrationContinueRest => 'Kalanı atla';

  @override
  String get migrationNotNow => 'Şimdi değil';

  @override
  String get importNewsTitle => 'Eski sürümdeki bazı veriler aktarılamadı';

  @override
  String importNewsPart(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'Ayarlar',
      'secrets': 'Oturum bilgileri',
      'history': 'İzleme geçmişi',
      'library': 'Yer imleri',
      'downloads': 'İndirilenler',
      'extensionData': 'Eklentilerin kaydettikleri',
      'extensions': 'Eklentiler',
      'other': 'Kütüphanenizin bir kısmı',
    });
    return '$_temp0';
  }

  @override
  String importNewsStays(String settings, String app) {
    return 'Eski sürümün verileri hâlâ bu cihazda. Şimdi veya daha sonra tekrar deneyin: $settings › $app.';
  }

  @override
  String importNewsExtensions(int count, String settings) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count eklentiyi',
      one: '$count eklentiyi',
    );
    return '$settings sayfasından $_temp0 yeniden kurmanız gerekiyor.';
  }

  @override
  String importNewsSignIns(String settings, String accounts) {
    return 'Daha önce takip hizmetlerinde oturum açtıysanız yeniden oturum açın: $settings › $accounts.';
  }

  @override
  String get homeNoPageBody =>
      'Eklentilerinizin hiçbiri Ana Sayfa\'ya içerik sunmuyor. Başlıkları Keşfet veya Ara sekmesinde bulabilirsiniz.';

  @override
  String get extAddonsTitle => 'Eklentileriniz';

  @override
  String get extAddonsOrder =>
      'Eklentilerde bu sırayla aranır. Bir başlığın detayları, onları bulan ilk eklentiden gelir.';

  @override
  String get extAddonsNone =>
      'Henüz eklenti yok. Adresiyle bir tane ekleyin veya aşağıdan seçin.';

  @override
  String get extAddonLink => 'Eklenti bağlantısı';

  @override
  String get extAddonHelp =>
      'Eklentinin adresini veya stremio:// bağlantısını yapıştırın. Eklentiyi web sitesinde ayarladıktan sonra oradaki Install düğmesinin bağlantısını kopyalayın.';

  @override
  String get extAddonCatalogs => 'Kataloglar';

  @override
  String extAddonAnswered(String when) {
    return 'Son yanıt: $when';
  }

  @override
  String extAddonNoAnswer(String when, String reason) {
    return 'Yanıt vermedi ($when): $reason';
  }

  @override
  String get extAddonNeedsSetup => 'Ayarlanmadı';

  @override
  String get extAddonOffHelps =>
      'Kapalı. Yine de diğer eklentilere detay ve arama sağlar.';

  @override
  String get extAddonSetUp => 'Ayarla';

  @override
  String extAddonSetUpNamed(String name) {
    return '$name eklentisini ayarla';
  }

  @override
  String extAddonSetUpElsewhere(String host) {
    return 'Telefonda veya bilgisayarda $host adresinde ayarlayın, ardından size verdiği bağlantıyı ekleyin.';
  }

  @override
  String get extAddonConfigure => 'Tarayıcıda yapılandır';

  @override
  String get extAddonAgain => 'Yeniden ekle';

  @override
  String extAddonAgainNamed(String name) {
    return '$name eklentisini yeniden ekle';
  }

  @override
  String extAddonPriority(int place, int count) {
    return 'Öncelik $place / $count';
  }

  @override
  String get extAddonMoveUp => 'Yukarı taşı';

  @override
  String get extAddonMoveDown => 'Aşağı taşı';

  @override
  String get extAddonCheck => 'Bu eklentiyi kontrol et';

  @override
  String get extAddonHelps => 'Diğer eklentilere yardım et';

  @override
  String get extAddonHelpsLine =>
      'Diğer eklentilerde olmayan detayları ve aramayı sağlar. Bu olmadan bazı başlıklar açılmaz.';

  @override
  String get extAddonRemoveBody =>
      'Katalogları ve kaynakları kaldırılır. Ondan kaydettiğiniz başlıklar kalır ve başka bir eklentide varsa açılır.';

  @override
  String get extAddonRemoveHelps =>
      'Diğer eklentilere detay ve arama sağlamaya devam eder.';

  @override
  String extAddonReplaced(String name) {
    return '$name güncellendi. Yeni kurulum eskisinin yerini aldı.';
  }

  @override
  String get extAddonServer => 'Sunucu';

  @override
  String get extAddonGives => 'Sağladıkları';

  @override
  String get extAddonAbout => 'Bu eklenti hakkında';

  @override
  String extAddonSearchHint(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count eklentide ara',
      one: '$count eklentide ara',
      zero: 'Eklenti ara',
    );
    return '$_temp0';
  }

  @override
  String extAddonNoMatch(String query) {
    return '“$query” ile eşleşen eklenti yok';
  }

  @override
  String get extAboutCinemeta =>
      'Stremio\'nun kendi film ve dizi listeleri, detaylarıyla birlikte';

  @override
  String get extAboutOpenSubtitles => 'Birçok dilde altyazı';

  @override
  String get extDiscoverTitle => 'Eklenti bul';

  @override
  String extDiscoverFailed(String reason) {
    return 'Eklenti listesi yüklenemedi: $reason';
  }

  @override
  String get extDiscoverEmpty => 'Stremio\'nun listesi şu anda boş.';

  @override
  String get extDiscoverOffline =>
      'Çevrimdışısınız. Bağlandığınızda tekrar deneyin.';

  @override
  String get extDiscoverUnread =>
      'Stremio\'nun listesi okunamadı. Daha sonra tekrar deneyin.';

  @override
  String extHubCheckingAddons(int done, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: 'Eklenti $done / $total kontrol ediliyor…',
      one: '$total eklenti kontrol ediliyor…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineAddons => 'Çevrimdışı · bağlantı gerekir';

  @override
  String extHubNotCheckedAddons(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count eklenti kontrol edilemedi',
      one: '$count eklenti kontrol edilemedi',
    );
    return '$_temp0';
  }

  @override
  String get extHubAutomaticAddons => 'Eklentiler otomatik güncellenir';

  @override
  String get extUpdateWebView => 'WebView\'u güncelle';

  @override
  String get libraryAllDownloads => 'Tüm indirmeler';

  @override
  String extHomeShows(String name) {
    return 'Ana Sayfa\'da artık $name var';
  }

  @override
  String get extAddonOnExplore => 'Katalogları artık Keşfet\'te';

  @override
  String get extensionPageAsks => 'Bir web sayfası';

  @override
  String get extListInstalled => 'Tüm kurulanlar';

  @override
  String get extReposInUse => 'Kullanılanlar';

  @override
  String get extReposMore => 'Diğer depolar';

  @override
  String extSearchRepositories(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString depoda ara',
      one: '$countString depoda ara',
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

    return '$countString / $totalString kurulu';
  }

  @override
  String extOnOfTotal(int count, int total) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return '$countString / $totalString etkin';
  }

  @override
  String playerSubtitleKeyRefused(
    String service,
    String settings,
    String accounts,
  ) {
    return '$service anahtarınızı kabul etmiyor. Yeniden girin: $settings › $accounts.';
  }

  @override
  String playerSubtitleSignInRefused(
    String service,
    String settings,
    String accounts,
  ) {
    return '$service adınızı veya parolanızı kabul etmiyor. Yeniden girin: $settings › $accounts.';
  }

  @override
  String get extReposFollowed => 'Takip edilen listeler';

  @override
  String playerQualityLoweredSlow(String quality, String better) {
    return 'Şimdi $quality. Bağlantı $better için çok yavaş.';
  }

  @override
  String playerSourceChangedSlow(String source, String before) {
    return 'Kaynak şimdi $source. $before çok yavaş yükleniyordu.';
  }

  @override
  String playerTooSlowOffer(String options, String tab) {
    return 'Bu kaynak çok yavaş yükleniyor. Diğerleri: $options › $tab';
  }

  @override
  String playOnDevice(String name) {
    return '$name cihazında oynat';
  }

  @override
  String playOnSent(String name) {
    return '$name cihazına gönderildi';
  }

  @override
  String playOnNotReached(String name) {
    return '$name yanıt vermiyor. Orada SkyStream\'i açın; iki cihaz da aynı Wi-Fi ağında olmalıdır.';
  }

  @override
  String playOnRefused(String name) {
    return '$name bu başlığı açamadı.';
  }

  @override
  String get phoneRemote => 'Telefonla kumanda';

  @override
  String get phoneRemoteLineHere =>
      'Buradaki SkyStream\'i bir telefonla yönetin';

  @override
  String get phoneRemoteLinePhone =>
      'TV\'nizdeki veya bilgisayarınızdaki SkyStream\'i yönetin';

  @override
  String get remoteAllow => 'Telefonların SkyStream\'i yönetmesine izin ver';

  @override
  String get remoteAllowLine => 'Ev ağınız üzerinden, internet olmadan';

  @override
  String get remoteStepNetwork => 'Telefonu aynı ev ağına bağlayın.';

  @override
  String remoteStepOpen(String settings, String page) {
    return 'Telefonda SkyStream\'i açın ve $settings › $page sayfasına gidin.';
  }

  @override
  String remoteStepChoose(String name) {
    return 'Orada $name cihazını seçin ve bu kodu yazın:';
  }

  @override
  String get remoteScan => 'Veya bu QR kodunu telefonun kamerasıyla tarayın.';

  @override
  String get remoteQrCode => 'Telefon bağlamak için QR kodu';

  @override
  String remoteAddressHere(String address) {
    return 'Telefon bu cihazı bulamıyor mu? Orada şu adresi yazın: $address';
  }

  @override
  String get remoteCodeSpent => 'Çok fazla yanlış kod girildi.';

  @override
  String get remotePhones => 'Telefonlar';

  @override
  String get remotePhoneUnnamed => 'Adsız telefon';

  @override
  String get remoteForgetPhone =>
      'Yeniden bağlayana kadar bu telefon buradaki SkyStream\'i yönetemez.';

  @override
  String get remoteForgetDevice =>
      'Yeniden bağlayana kadar bu telefon o cihazı yönetemez.';

  @override
  String get remoteNotSeen =>
      'Telefonlar bu cihazı kendiliğinden bulamıyor. Telefonda bu cihazın adresini yazın.';

  @override
  String get remoteNotAllowed =>
      'SkyStream\'in ağınızdaki cihazları bulmasına izin verilmiyor. Bu cihazın ayarlarında, Yerel Ağ altında izin verin.';

  @override
  String get remoteNotOpened => 'Telefonla kumanda etkinleştirilemedi.';

  @override
  String get remoteNoNetwork => 'Bu cihaz bir ev ağına bağlı değil.';

  @override
  String get remoteWindows =>
      'Hiçbir telefon bağlanamıyor mu? Windows\'ta bu ağı özel ağ olarak ayarlayın. Bu yetmezse bir yöneticinin güvenlik duvarında SkyStream\'e izin vermesi gerekir.';

  @override
  String get remoteYourDevices => 'Cihazlarınız';

  @override
  String get remoteNearby => 'Bu ağda';

  @override
  String get remoteLooking => 'TV\'ler ve bilgisayarlar aranıyor…';

  @override
  String remoteHowTo(String settings, String page) {
    return 'TV\'de veya bilgisayarda SkyStream\'i açın, $settings › $page sayfasına gidin ve özelliği etkinleştirin. İki cihaz da aynı Wi-Fi ağında olmalıdır. Otellerdeki gibi cihazları birbirinden ayıran ağlarda çalışmaz.';
  }

  @override
  String get remoteTypeAddress => 'Adres yaz';

  @override
  String get remoteTypeAddressLine =>
      'TV\'de veya bilgisayarda kodun altında yazar';

  @override
  String get remoteAddress => 'Adres';

  @override
  String get remoteAddressWrong => 'Bu, ev ağındaki bir adres değil';

  @override
  String get remoteNobodyThere => 'SkyStream bu adreste yanıt vermiyor';

  @override
  String remoteCodeHelp(String name) {
    return '$name cihazının gösterdiği altı rakamı yazın.';
  }

  @override
  String get remoteConnect => 'Bağlan';

  @override
  String remoteInvite(String name) {
    return 'Bu telefon $name cihazına bağlansın mı?';
  }

  @override
  String get remoteInviteBody =>
      'Bağlandıktan sonra oradaki SkyStream\'i yönetebilir.';

  @override
  String remoteInviteKnown(String name) {
    return '$name zaten bağlı. Yalnızca ekranındaki kodu az önce taradıysanız yeniden bağlanın.';
  }

  @override
  String get remoteWrongCode => 'Bu kod yanlış. Ekrana bakıp yeniden yazın.';

  @override
  String remoteShowsNone(String name, String settings, String page) {
    return '$name şu anda kod göstermiyor. Orada $settings › $page sayfasını açın.';
  }

  @override
  String remoteBusy(String name) {
    return '$name başka bir telefonla meşgul. Birazdan tekrar deneyin.';
  }

  @override
  String remoteForgotten(String name) {
    return '$name artık bu telefonu tanımıyor. Yeniden bağlanın.';
  }

  @override
  String remoteVersions(String name) {
    return 'SkyStream\'i hem bu telefonda hem de $name cihazında güncelleyin.';
  }

  @override
  String remoteConnecting(String name) {
    return '$name cihazına bağlanıyor…';
  }

  @override
  String remotePlayingOn(String name) {
    return '$name cihazında oynatılıyor';
  }

  @override
  String remoteTitleLooking(String title) {
    return '$title aranıyor…';
  }

  @override
  String remoteTitleMissing(String title) {
    return '$title, eklentilerinizin hiçbirinde yok.';
  }

  @override
  String get remoteButtons => 'Düğmeler';

  @override
  String get remoteKeyboard => 'Klavye';

  @override
  String remoteTypeOn(String name) {
    return '$name cihazında yazın';
  }

  @override
  String get remoteTypeHidden =>
      'Orada zaten yazılı olanlar burada gösterilmez.';

  @override
  String get remoteUp => 'Yukarı';

  @override
  String get remoteDown => 'Aşağı';

  @override
  String get profiles => 'Profiller';

  @override
  String get profilesLine => 'Herkesin kendi geçmişi ve yer imleri olur';

  @override
  String get profilesNote =>
      'Her profilin kendi geçmişi, yer imleri ve takip hizmeti hesapları vardır.';

  @override
  String get profilesSwitch =>
      'Profil değiştirmek için Ana Sayfa\'nın üst kısmındaki resme basın.';

  @override
  String get profileSwitch => 'Profil değiştir';

  @override
  String get profileWho => 'Kim izliyor?';

  @override
  String get profileAdd => 'Profil ekle';

  @override
  String get profilesEdit => 'Profilleri düzenle';

  @override
  String get profileEdit => 'Profili düzenle';

  @override
  String get profileFirst => 'Profil 1';

  @override
  String profileLocked(String name) {
    return '$name, PIN ile açılır';
  }

  @override
  String get profileName => 'Ad';

  @override
  String get profileNameNeeded => 'Bir ad yazın';

  @override
  String profileNameLong(int count) {
    return 'En fazla $count karakter';
  }

  @override
  String profilesFull(int count) {
    return 'Bu cihazda en fazla $count profil olabilir';
  }

  @override
  String get profilePin => 'PIN';

  @override
  String get profilePinAsked => 'Bu profil açılırken sorulur';

  @override
  String get profilePinChange => 'PIN\'i değiştir';

  @override
  String profilePinOf(String name) {
    return '$name profilinin PIN\'i';
  }

  @override
  String get profilePinChoose => 'Bir PIN seçin';

  @override
  String get profilePinAgain => 'Bir kez daha yazın';

  @override
  String get profilePinDiffers => 'İki PIN aynı değil. Yeniden seçin.';

  @override
  String get profilePinNote => 'Dört rakam';

  @override
  String profilePinWrong(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Yanlış PIN. $count deneme hakkınız kaldı',
      one: 'Yanlış PIN. $count deneme hakkınız kaldı',
    );
    return '$_temp0';
  }

  @override
  String profilePinWait(String time) {
    return 'Çok fazla yanlış PIN girildi. $time sonra tekrar deneyin';
  }

  @override
  String profilePinDigits(int count, int all) {
    return '$all rakamdan $count tanesi yazıldı';
  }

  @override
  String get profilePinDelete => 'Son rakamı sil';

  @override
  String get profilePinForgot => 'PIN\'i mi unuttunuz?';

  @override
  String profileForgetTitle(String name) {
    return '$name profili bu cihazdan kaldırılsın mı?';
  }

  @override
  String profileEmptyTitle(String name) {
    return 'Bu cihazda $name profilinin içeriği temizlensin mi?';
  }

  @override
  String get profileForgetBody =>
      'Unutulan PIN gösterilemez ve atlanamaz. Bu işlem, profilin bu cihazdaki geçmişini, yer imlerini, izlendi işaretlerini ve takip hizmetlerindeki oturum bilgilerini siler.';

  @override
  String get profileForget => 'Kaldır';

  @override
  String get profileEmpty => 'Temizle';

  @override
  String get profileDelete => 'Profili sil';

  @override
  String profileDeleteTitle(String name) {
    return '$name profili silinsin mi?';
  }

  @override
  String get profilesResetOthers =>
      'Bu cihazdaki diğer profiller, içlerindeki her şeyle birlikte silinir.';

  @override
  String get profileDeleteBody =>
      'Bu işlem, profilin geçmişini, yer imlerini, izlendi işaretlerini ve takip hizmetlerindeki oturum bilgilerini siler. Eşitleniyorsa bunlar diğer cihazlarınızdan da silinir.';

  @override
  String get profileKeptApart => 'Ayrı tutulanlar';

  @override
  String get profileOwnHistory => 'Geçmiş, yer imleri, izlendi işaretleri';

  @override
  String get profileOwnHistoryNote => 'Her profilde ayrıdır';

  @override
  String get profileOwnTrackers => 'Takip hizmeti hesapları';

  @override
  String get profileShared =>
      'Eklentiler, indirmeler ve uygulama ayarları bu cihazı kullanan herkes için ortaktır.';

  @override
  String get profilePinIsALock =>
      'PIN, başkalarının profile girmesini önler. Hiçbir şeyi şifrelemez.';

  @override
  String get profileFaceSmile => 'Gülümseyen';

  @override
  String get profileFaceLaugh => 'Kahkaha atan';

  @override
  String get profileFaceShades => 'Güneş gözlüklü';

  @override
  String get profileFaceSurprise => 'Şaşkın';

  @override
  String get profileFaceSquint => 'Gözleri sımsıkı kapalı';

  @override
  String get profileFaceWink => 'Göz kırpan';

  @override
  String get profileFaceSleep => 'Uyuyan';

  @override
  String get profileFaceTongue => 'Dili dışarıda';

  @override
  String get backupAndSync => 'Yedekleme ve eşitleme';

  @override
  String get backupAndSyncLine =>
      'Verilerinizi bir dosyaya kaydedin veya geri getirin';

  @override
  String get backupAndSyncLineBoth =>
      'Verileriniz tüm cihazlarınızda veya bir dosyada';

  @override
  String get backup => 'Yedek';

  @override
  String get backupSave => 'Yedek kaydet';

  @override
  String get backupSaveLine =>
      'Geçmiş, yer imleri, eklentiler ve ayarlar tek dosyada';

  @override
  String get backupRestoreFrom => 'Dosyadan geri yükle';

  @override
  String get backupRestoreFromLine => 'Önce içinde ne olduğunu görürsünüz';

  @override
  String get backupUndo => 'Son geri yüklemeyi geri al';

  @override
  String get backupUndoLine => 'SkyStream kapatılana kadar mümkün';

  @override
  String get backupProtect => 'Parolayla koru';

  @override
  String get backupOpenNote =>
      'Dosyayı eline geçiren herkes okuyabilir. Bu yüzden oturum bilgileriniz, API anahtarlarınız, Stremio eklentilerinin adresleri ve eklentilerin sakladığı veriler dosyaya eklenmez.';

  @override
  String get backupSealedNote =>
      'Oturum bilgileriniz dahil her şey dosyaya eklenir. Parola olmadan dosyayı kimse açamaz. Parolayı sıfırlamanın hiçbir yolu yoktur.';

  @override
  String get backupPasswordAgain => 'Parola, bir kez daha';

  @override
  String backupPasswordShort(int count) {
    return 'En az $count karakter';
  }

  @override
  String get backupPasswordDiffers => 'İki parola aynı değil';

  @override
  String get backupNobody => 'Bir profil işaretleyin';

  @override
  String get backupSaveShort =>
      'Bir oturum bilgisi veya anahtar okunamadı ve dosyada eksik.';

  @override
  String get backupSaved => 'Yedek kaydedildi';

  @override
  String get backupSaveFailed => 'Yedek kaydedilemedi';

  @override
  String backupNoneFound(String folder) {
    return '$folder klasöründe SkyStream\'in görebildiği bir yedek yok';
  }

  @override
  String get backupOtherFile => 'Başka bir dosya seç';

  @override
  String get backupNoWindow => 'Bu cihazda dosya seçmek için bir pencere yok.';

  @override
  String get backupNotOne => 'Bu dosya bir SkyStream yedeği değil.';

  @override
  String get backupNewer =>
      'Bu yedek daha yeni bir SkyStream sürümünden. Önce uygulamayı güncelleyin.';

  @override
  String get backupDamaged => 'Bu yedek hasarlı veya eksik.';

  @override
  String get backupTooLarge => 'Bu, bir yedek için çok büyük.';

  @override
  String get backupOpenHelp =>
      'Bu yedek korumalı. Kaydedilirken belirlenen parolayı yazın.';

  @override
  String get backupOpen => 'Yedeği aç';

  @override
  String get backupWrongPassword => 'Bu, yedeğin parolası değil';

  @override
  String get backupRestore => 'Geri yükle';

  @override
  String backupFrom(String system, String date) {
    return 'SkyStream yedeği: $system, $date';
  }

  @override
  String backupFromDate(String date) {
    return 'SkyStream yedeği: $date';
  }

  @override
  String get backupTrust =>
      'Yalnızca kendi oluşturduğunuz veya güvendiğiniz bir yedeği geri yükleyin.';

  @override
  String get backupHistory => 'Geçmiş ve izlendi işaretleri';

  @override
  String backupTitles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count başlık',
      one: '$count başlık',
    );
    return '$_temp0';
  }

  @override
  String backupEpisodes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count bölüm',
      one: '$count bölüm',
    );
    return '$_temp0';
  }

  @override
  String backupRepositories(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count depo',
      one: '$count depo',
    );
    return '$_temp0';
  }

  @override
  String get backupSettingsHold => 'Oynatıcı, altyazılar, ağ ve daha fazlası';

  @override
  String get backupAccountsHold =>
      'Oturum bilgileri, parolalar ve API anahtarları';

  @override
  String get backupAccountsNone => 'Yalnızca parolalı yedeklerde bulunur';

  @override
  String get backupNone => 'Bu yedekte yok';

  @override
  String get backupHere => 'Şu anda bu cihazda olanlar';

  @override
  String get backupKeep => 'Koru ve ekle';

  @override
  String get backupKeepNote =>
      'Buradaki her şey kalır. Bir öge ikisinde de varsa daha yeni olan geçerli olur.';

  @override
  String get backupReplace => 'Üzerine yaz';

  @override
  String get backupNotWhole =>
      'Bu dosyanın bir bölümü eksik veya okunamıyor. Bu yüzden yalnızca buradakilere eklenebilir; hiçbir şeyin üzerine yazılmaz.';

  @override
  String get backupReplaceNote =>
      'İşaretlediğiniz bölümler yedekteki hâline gelir. Bu bölümlerde olup yedekte olmayanlar bu cihazdan silinir.';

  @override
  String get backupReplaceTitle => 'Buradakilerin üzerine yazılsın mı?';

  @override
  String get backupCanUndo =>
      'Bunu SkyStream kapatılana kadar geri alabilirsiniz.';

  @override
  String get backupRestored => 'Yedek geri yüklendi';

  @override
  String backupAdded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count öge eklendi',
      one: '$count öge eklendi',
    );
    return '$_temp0';
  }

  @override
  String backupChanged(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count öge değişti',
      one: '$count öge değişti',
    );
    return '$_temp0';
  }

  @override
  String backupRemoved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count öge silindi',
      one: '$count öge silindi',
    );
    return '$_temp0';
  }

  @override
  String get backupNothingNew => 'Her şey zaten buradaydı.';

  @override
  String backupUnread(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count öge okunamadı.',
      one: '$count öge okunamadı.',
    );
    return '$_temp0';
  }

  @override
  String backupAddonsByHand(String names) {
    return 'Bu depoları ve Stremio eklentilerini kendiniz yeniden ekleyin, adresleri dosyada yok: $names';
  }

  @override
  String get backupStartsAnew =>
      'Oturum bilgilerinin geçerli olması için SkyStream şimdi yeniden başlayacak.';

  @override
  String get backupRestoreFailed =>
      'Her şey geri gelmedi. Tekrar deneyin veya “Yedekleme ve eşitleme” altından geri alın.';

  @override
  String get backupUndoTitle => 'Son geri yükleme geri alınsın mı?';

  @override
  String get backupUndoBody =>
      'Yedeğin getirdikleri veya değiştirdikleri önceki hâline döner. O zamandan beri sizin değiştirdikleriniz kalır. Kurulan eklentiler de kalır.';

  @override
  String get backupUndoKeepsAccounts =>
      'Oturum bilgileriniz şimdiki hâliyle kalır, çünkü geri yüklemeden önce bazıları okunamadı.';

  @override
  String get backupUndone => 'Geri yükleme geri alındı';

  @override
  String get collections => 'Koleksiyonlar';

  @override
  String get collectionsAllBookmarks => 'Tüm yer imleri';

  @override
  String get collectionNew => 'Yeni koleksiyon';

  @override
  String get collectionAdd => 'Koleksiyona ekle';

  @override
  String collectionTitles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count başlık',
      one: '$count başlık',
      zero: 'Henüz başlık yok',
    );
    return '$_temp0';
  }

  @override
  String get collectionName => 'Ad';

  @override
  String collectionNameFault(int count) {
    return 'En fazla $count karakterlik bir ad verin.';
  }

  @override
  String get collectionRename => 'Yeniden adlandır';

  @override
  String get collectionChangeOrder => 'Sırayı değiştir';

  @override
  String get collectionOrderByRemote =>
      'Bir başlığı almak için OK tuşuna basın, oklarla taşıyın, ardından yeniden OK tuşuna basın.';

  @override
  String get fieldPressOk => 'Yazmak için OK tuşuna basın';

  @override
  String get collectionOrderByHand =>
      'Başlıkları istediğiniz sıraya sürükleyin.';

  @override
  String collectionPlace(int number, int count) {
    return '$number / $count';
  }

  @override
  String collectionDeleteAsk(String name) {
    return '“$name” koleksiyonu silinsin mi?';
  }

  @override
  String get collectionDeleteKeeps =>
      'İçindeki başlıklar yer imlerinizde kalır.';

  @override
  String get collectionTakeOut => 'Bu koleksiyondan kaldır';

  @override
  String collectionAdded(String name) {
    return '“$name” koleksiyonuna eklendi';
  }

  @override
  String collectionTakenOut(String name) {
    return '“$name” koleksiyonundan kaldırıldı';
  }

  @override
  String get collectionEmpty =>
      'Başlık eklemek için o başlığın menüsünden “Koleksiyona ekle” seçeneğini seçin.';

  @override
  String get sync => 'Eşitleme';

  @override
  String get syncLine =>
      'Geçmiş, yer imleri, izlendi işaretleri, eklentiler ve ayarlar. Bu cihazdan çıkmadan önce şifrelenir.';

  @override
  String get syncLater =>
      'Sunucuya şu anda ulaşılamıyor. Uygulama kendiliğinden yeniden dener.';

  @override
  String get syncWaiting =>
      'Bağlandı. Diğer cihazınızdaki verilerin buraya gelebilmesi için SkyStream\'i orada da açın.';

  @override
  String get syncGone =>
      'Eşitleme sona erdi: Ya başka bir cihazda sonlandırıldı ya da bu cihaz uzun süre kullanılmadı. Bu cihazdakiler kalır. Devam etmek için eşitlemeyi yeniden etkinleştirin veya bir kod girin.';

  @override
  String get syncTooOld =>
      'Başka bir cihazda daha yeni bir SkyStream var. Eşitlemeye devam etmek için bu cihazdakini güncelleyin.';

  @override
  String get syncStuck =>
      'Eşitleme sürdürülemiyor: Bu cihazın parola kasası kilitli veya depolama alanı dolu. Uygulama kendiliğinden yeniden dener.';

  @override
  String get syncHeld =>
      'SkyStream daha önce düzgün başlamadığı için eşitleme duraklatıldı. Uygulamayı kapatıp yeniden açın, ardından tekrar deneyin.';

  @override
  String get syncNotKept =>
      'Bu cihaz, eşitleme anahtarını saklayamadı. Parola kasası kilitli olabilir: Kilidini açın veya cihazı yeniden başlatın, ardından tekrar deneyin.';

  @override
  String get syncKeyUnprotected =>
      'Bu cihazın korumalı depolama alanı SkyStream\'in eşitleme anahtarını kabul etmiyor, bu yüzden anahtar, uygulamanın kendi ayar dosyasında tutuluyor. Bu dosyayı okuyan herkes (Mac\'te diğer programlar da okuyabilir) cihazlarınızın paylaştıklarını görüp değiştirebilir.';

  @override
  String get syncYourDevices => 'Cihazlarınız';

  @override
  String syncSynced(String when) {
    return 'Eşitlendi: $when';
  }

  @override
  String get syncThisDevice => 'Bu cihaz';

  @override
  String get syncPhone => 'Telefon';

  @override
  String get syncTablet => 'Tablet';

  @override
  String get syncTv => 'TV';

  @override
  String get syncComputer => 'Bilgisayar';

  @override
  String get syncAdd => 'Cihaz ekle';

  @override
  String get syncAddLine => 'Taramak veya yazmak için bir kod gösterir';

  @override
  String get syncPicture => 'QR kodu, aynı kod yanında yazılı';

  @override
  String get syncScan => 'Bunu diğer cihazla tarayın';

  @override
  String syncOrType(String settings, String page, String enter) {
    return 'Veya orada $settings › $page › $enter yolunu izleyip bu kodu yazın:';
  }

  @override
  String get syncOnce => 'Bir kez kullanılır, 10 dakika geçerlidir';

  @override
  String get syncRanOut => 'Bu kodun süresi doldu.';

  @override
  String syncCame(String name) {
    return '$name bağlandı';
  }

  @override
  String get syncEnter => 'Kod gir';

  @override
  String get syncEnterLine => 'Verilerinizin bulunduğu bir cihazdan';

  @override
  String syncEnterHelp(String settings, String page, String add) {
    return 'Verilerinizin bulunduğu cihazda $settings › $page › $add yolunu izleyin. Orada gösterilen kodu buraya yazın.';
  }

  @override
  String get syncConnecting => 'Bağlanıyor… Bu birkaç saniye sürebilir.';

  @override
  String get syncCodeShort => 'Kod, harf ve rakamlardan oluşan 12 karakterdir';

  @override
  String get syncCodeWrong =>
      'Bu kod çalışmıyor veya artık geçerli değil. Her kod yalnızca bir kez ve 10 dakika boyunca kullanılabilir: Diğer cihazda yeni bir kod gösterin.';

  @override
  String get syncTooMany =>
      'Ağınızdan çok fazla deneme yapıldı. Bir saat bekleyin, ardından tekrar deneyin.';

  @override
  String get syncTooManyToday =>
      'Bugün ağınızdan çok fazla deneme yapıldı. Yarın tekrar deneyin.';

  @override
  String get syncFull =>
      'Sunucuda şu anda yeni cihazlar için yer yok. Başka bir gün tekrar deneyin.';

  @override
  String get syncUnreachable =>
      'Sunucuya ulaşılamıyor. Bağlantınızı kontrol edin veya daha sonra tekrar deneyin. Hiçbir şey değiştirilmedi.';

  @override
  String get syncAskTitle =>
      'Verileriniz bu kodun ait olduğu cihazlarla paylaşılsın mı?';

  @override
  String get syncAskShared =>
      'Bundan sonra bu cihaz ve kodun ait olduğu cihazlar geçmişi, yer imlerini, izlendi işaretlerini, profilleri, eklentileri ve ayarları karşılıklı olarak paylaşır.';

  @override
  String get syncAskHistories =>
      'Buradaki geçmiş ile oradaki geçmiş birleşir ve bir daha ayrılamaz.';

  @override
  String syncAskProfile(String name) {
    return '$name profili, oradaki ilk profille tek profil olur. Geçmişleri birleşir ve bir daha ayrılamaz.';
  }

  @override
  String get syncAskStays =>
      'Oturum bilgileri, anahtarlar, parolalar ve indirmeler bu cihazda kalır.';

  @override
  String get syncAskOwn =>
      'Yalnızca bu kod önünüzde duran kendi cihazınızda görünüyorsa devam edin. Kodu size başka biri gönderdiyse bu kişi ne izlediğinizi görür ve bunu değiştirebilir, onun eklentileri de bu cihaza gelir.';

  @override
  String get syncConnect => 'Bağlan';

  @override
  String get syncJoined =>
      'Bağlandı. Diğer cihazlarınızdaki veriler arka planda gelir.';

  @override
  String get syncAlready => 'Bu cihaz zaten eşitleniyor';

  @override
  String syncAlreadyLine(String sync) {
    return 'Başka cihazlara bağlamak için önce burada “$sync” özelliğini kapatın.';
  }

  @override
  String get syncOffTitle => 'Eşitleme kapatılsın mı?';

  @override
  String get syncOffLine =>
      'Bu cihazdakiler burada kalır, diğerleri bu cihaz olmadan devam eder. Veya eşitlemeyi tüm cihazlarda sonlandırın: O zaman sunucuda tutulanlar silinir.';

  @override
  String get syncOffHere => 'Yalnızca burada';

  @override
  String get syncOffAll => 'Tüm cihazlarda';

  @override
  String get syncAddons => 'Elle eklenecekler';

  @override
  String syncAddonsBody(String page, String names) {
    return 'Adreslerinde kişisel bir anahtar bulunabileceği için eşitlenmezler. $page sayfasından ekleyin: $names';
  }

  @override
  String get backupOthersToo =>
      'Bu cihazla eşitlenen diğer cihazlarınız da değişir.';

  @override
  String backupSyncIsEasier(String sync) {
    return 'Verilerinizi başka bir cihaza taşımak için “$sync” daha kolaydır: Dosya gerekmez.';
  }

  @override
  String get settingsResetEndsSync =>
      'Eşitleme bu cihazda sona erer. Diğer cihazlarınızdaki veriler kalır.';

  @override
  String get backupUndoConfirm => 'Geri yüklemeyi geri al';

  @override
  String get discordStatus => 'Discord durumu';

  @override
  String get discordStatusLine =>
      'Discord\'daki arkadaşlarınıza ne izlediğinizi gösterir';

  @override
  String get forYou => 'Sizin İçin';

  @override
  String get forYouLine =>
      'Ana Sayfa\'da, izlediklerinize ve yer imlerinize göre seçilen bir liste';

  @override
  String get notInterested => 'İlgilenmiyorum';

  @override
  String accountPageHelpOpen(String service) {
    return '$service sayfasını açın ve orada SkyStream\'e izin verin.';
  }

  @override
  String get accountPageHelpTv =>
      'QR kodunu telefonunuzla tarayın veya herhangi bir cihazda adrese gidin. Ardından orada SkyStream\'e izin verin.';

  @override
  String accountPageNoBrowser(String address) {
    return 'Tarayıcı açılmadı. Herhangi bir cihazda $address adresine gidin.';
  }

  @override
  String get accountTmdbKeeps =>
      'İzleme listeniz ve puanlarınız TMDB hesabınızda kalır.';

  @override
  String get tmdbWatchlist => 'TMDB izleme listesi';

  @override
  String get tmdbWatchlistAdd => 'TMDB izleme listesine ekle';

  @override
  String get tmdbWatchlistRemove => 'TMDB izleme listesinden kaldır';

  @override
  String get tmdbWatchlistEmpty =>
      'Başlık eklemek için o başlığın menüsünden “TMDB izleme listesine ekle” seçeneğini seçin.';

  @override
  String get tmdbRate => 'TMDB\'de puanla';

  @override
  String get tmdbRatingRemove => 'Puanı kaldır';

  @override
  String get tmdbRatingRemoved => 'Puan kaldırıldı';

  @override
  String tmdbStars(int count) {
    return '10 üzerinden $count yıldız';
  }

  @override
  String get debridServiceNames => 'Real-Debrid, AllDebrid, TorBox';

  @override
  String get importNewsDone => 'Artık her şey burada';

  @override
  String get importNewsNotThisTime => 'Bu sefer de olmadı';

  @override
  String get importNewsStartsAnew =>
      'Aktarılanları göstermek için SkyStream şimdi yeniden başlayacak.';

  @override
  String get titleOfflineSaved => 'Çevrimdışı · indirilenler gösteriliyor';

  @override
  String get server => 'Sunucu';

  @override
  String get serverLineOurs =>
      'Eşitleme ve izleme partileri SkyStream sunucusu üzerinden yürür';

  @override
  String serverLineOwn(String server) {
    return 'Eşitleme ve izleme partileri şu sunucu üzerinden yürür: $server';
  }

  @override
  String get serverLineNone =>
      'Eşitleme ve izleme partileri için: size ait bir sunucu';

  @override
  String get serverHelp =>
      'SkyStream her şeyi bu cihazdan çıkmadan önce şifreler. SkyStream sunucusunu kullanmak istemiyorsanız ücretsiz olarak kendi sunucunuzu yayına alabilirsiniz.';

  @override
  String get serverGuide => 'Nasıl kurulur?';

  @override
  String get serverUse => 'Bu sunucuyu kullan';

  @override
  String get serverUseOurs => 'SkyStream sunucusunu kullan';

  @override
  String get serverWantsHttps =>
      'Ev ağınızın dışında adres https:// ile başlamalıdır.';

  @override
  String get serverNotReached =>
      'Sunucu yanıt vermiyor. Adresi ve bağlantınızı kontrol edin.';

  @override
  String get serverOther =>
      'Bu adreste bir şey var ama SkyStream için bir sunucu değil.';

  @override
  String get serverUnready =>
      'Bu sunucunun kurulumu tamamlanmamış veya sunucu çok eski. Kurulumu bilgisayarınızda yeniden çalıştırın.';

  @override
  String get serverMoveTitle => 'Bu cihaz şu anki eşitlemeden ayrılsın mı?';

  @override
  String get serverMoveBody =>
      'Bu cihaz diğer sunucu üzerinden yeni bir eşitleme başlatır. Bu cihazdakiler kalır. Diğer cihazlarınız bu cihaz olmadan birlikte devam eder. Sonra onları yeni eşitlemeye ekleyin.';

  @override
  String syncAskServer(String server) {
    return 'Diğer cihazların eşitlemesi SkyStream sunucusu yerine $server sunucusu üzerinden yürüyor. Bu cihaz da artık izleme partileri dahil o sunucuyu kullanır.';
  }

  @override
  String get syncAskServerOurs =>
      'Diğer cihazların eşitlemesi SkyStream sunucusu üzerinden yürüyor. Bu cihaz da izleme partileri dahil yeniden onu kullanır.';

  @override
  String syncOtherServer(String server) {
    return 'Diğer cihazınız başka bir sunucu kullanıyorsa önce burada “$server” bölümünden aynısını seçin.';
  }

  @override
  String syncAddServer(String row, String server) {
    return 'Kodu elle yazacaksanız önce orada “$row” bölümüne şu sunucuyu girin: $server';
  }

  @override
  String partyAskTitle(String server) {
    return '$server sunucusuna bağlanılsın mı?';
  }

  @override
  String get partyAskBody =>
      'Bu izleme partisi SkyStream sunucusunda değil, birinin kendi işlettiği bir sunucuda. Sunucuyu işleten kişi internet adresinizi ve ne zaman orada olduğunuzu görür; başlıkları, adları ve mesajları görmez. Yalnızca sizi kimin davet ettiğini biliyorsanız devam edin.';

  @override
  String partyOn(String server) {
    return 'Bu izleme partisi $server sunucusunda.';
  }

  @override
  String get partyInviteLine =>
      'Diğerlerine daveti gönderin veya görseli taratın. Kod tek başına yeterli değildir.';

  @override
  String get partyInviteCopy => 'Daveti kopyala';

  @override
  String partyInvitationLink(String title, String link) {
    return 'SkyStream\'de benimle birlikte izle: $title. Bu bağlantıyı aç ya da SkyStream\'de Ayarlar\'ı aç, “Kodla katıl” seçeneğine gir ve bağlantıyı oraya yapıştır: $link';
  }

  @override
  String get partyPasteInvitation =>
      'Parti ayrı bir sunucudaysa davetin tamamını buraya yapıştırın.';

  @override
  String get partyTryOurs => 'SkyStream sunucusunda ara';

  @override
  String get titleDownloadOnMobileData => 'Mobil veri kullanıyorsunuz.';
}
