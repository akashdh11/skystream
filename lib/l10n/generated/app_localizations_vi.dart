// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Vietnamese (`vi`).
class AppLocalizationsVi extends AppLocalizations {
  AppLocalizationsVi([String locale = 'vi']) : super(locale);

  @override
  String get appTitle => 'SkyStream';

  @override
  String get languageName => 'Tiếng Việt';

  @override
  String get home => 'Trang chủ';

  @override
  String get search => 'Tìm kiếm';

  @override
  String get explore => 'Khám phá';

  @override
  String get exploreAnime => 'Khám phá anime';

  @override
  String get library => 'Thư viện';

  @override
  String get settings => 'Cài đặt';

  @override
  String get extensions => 'Tiện ích mở rộng';

  @override
  String get retry => 'Thử lại';

  @override
  String get factoryReset => 'Đặt lại toàn bộ';

  @override
  String get startupError => 'Lỗi khởi động';

  @override
  String get general => 'Chung';

  @override
  String get recordWatchHistory => 'Lưu lịch sử xem';

  @override
  String get fullScreenMode => 'Toàn màn hình';

  @override
  String get defaultHomeScreen => 'Màn hình chính mặc định';

  @override
  String get player => 'Trình phát';

  @override
  String get defaultPlayer => 'Trình phát mặc định';

  @override
  String get leftGesture => 'Cử chỉ bên trái';

  @override
  String get rightGesture => 'Cử chỉ bên phải';

  @override
  String get doubleTapToSeek => 'Chạm hai lần để tua';

  @override
  String get swipeToSeek => 'Vuốt để tua';

  @override
  String get seekDuration => 'Thời gian tua';

  @override
  String get defaultResizeMode => 'Chế độ thu phóng mặc định';

  @override
  String get hardwareDecoding => 'Giải mã phần cứng';

  @override
  String get network => 'Mạng';

  @override
  String get dnsOverHttps => 'DNS qua HTTPS';

  @override
  String get dohProvider => 'Nhà cung cấp DoH';

  @override
  String get githubProxy => 'Proxy GitHub';

  @override
  String get githubProxySubtitle =>
      'Định tuyến tải xuống tiện ích mở rộng qua jsDelivr để vượt chặn của nhà mạng.';

  @override
  String get manageExtensions => 'Quản lý tiện ích';

  @override
  String get resetDataKeepExtensions => 'Xóa dữ liệu (Giữ lại tiện ích)';

  @override
  String get developer => 'Nhà phát triển';

  @override
  String get developerOptions => 'Tùy chọn nhà phát triển';

  @override
  String get about => 'Giới thiệu';

  @override
  String get version => 'Phiên bản';

  @override
  String get openSourceLicences => 'Giấy phép nguồn mở';

  @override
  String get openSourceLicencesSubtitle =>
      'SkyStream là phần mềm tự do theo giấy phép GNU GPL v3';

  @override
  String get appLegalese =>
      'Bản quyền © 2025–2026 thuộc về những người đóng góp cho SkyStream.\nSkyStream là phần mềm tự do: bạn có thể phân phối lại và sửa đổi phần mềm này theo các điều khoản của Giấy phép Công cộng GNU (GNU General Public License), phiên bản 3. Phần mềm này HOÀN TOÀN KHÔNG CÓ BẢO HÀNH. Mã nguồn có tại github.com/akashdh11/skystream.';

  @override
  String get enabled => 'Đã bật';

  @override
  String get disabled => 'Đã tắt';

  @override
  String get discord => 'Discord';

  @override
  String get discordSubtitle => 'Tham gia máy chủ của chúng tôi';

  @override
  String get telegram => 'Telegram';

  @override
  String get telegramSubtitle => 'Tham gia kênh của chúng tôi';

  @override
  String developedBy(String name) {
    return 'Được phát triển bởi $name';
  }

  @override
  String get system => 'Hệ thống';

  @override
  String get dark => 'Tối';

  @override
  String get light => 'Sáng';

  @override
  String get later => 'Để sau';

  @override
  String get updateNow => 'Cập nhật ngay';

  @override
  String get save => 'Lưu';

  @override
  String get cancel => 'Hủy';

  @override
  String get close => 'Đóng';

  @override
  String get delete => 'Xóa';

  @override
  String get viewDetails => 'Xem chi tiết';

  @override
  String get clearAll => 'Xóa tất cả';

  @override
  String get all => 'Tất cả';

  @override
  String get none => 'Không có';

  @override
  String get confirmDownload => 'Xác nhận tải xuống';

  @override
  String get downloadNow => 'Tải ngay';

  @override
  String get downloadUnavailable => 'Không khả dụng';

  @override
  String get selectAnotherSource => 'Chọn nguồn khác';

  @override
  String get watchHistoryCleared => 'Đã xóa lịch sử xem';

  @override
  String get downloadingUpdate => 'Đang tải bản cập nhật…';

  @override
  String updateAvailableTag(String tag) {
    return 'Có bản cập nhật: $tag';
  }

  @override
  String get selectProviderToStart => 'Chọn một nguồn để bắt đầu xem';

  @override
  String get continueWatching => 'Tiếp tục xem';

  @override
  String get noInternetConnection => 'Không có kết nối Internet';

  @override
  String get goToDownloads => 'Đi đến phần tải xuống';

  @override
  String get selectProvider => 'Chọn nguồn cung cấp';

  @override
  String get searchHint => 'Tìm phim, chương trình…';

  @override
  String get recentSearches => 'Tìm kiếm gần đây';

  @override
  String removeFromSearchHistory(String query) {
    return 'Xóa “$query” khỏi lịch sử tìm kiếm';
  }

  @override
  String get noResultsFound => 'Không tìm thấy kết quả.';

  @override
  String get popularMovies => 'Phim phổ biến';

  @override
  String get popularTVShows => 'Chương trình TV phổ biến';

  @override
  String get newMovies => 'Phim mới';

  @override
  String get newTVShows => 'Chương trình TV mới';

  @override
  String get featuredMovies => 'Phim nổi bật';

  @override
  String get featuredTVShows => 'Chương trình TV nổi bật';

  @override
  String get downloads => 'Tải xuống';

  @override
  String get bookmarks => 'Đã lưu';

  @override
  String get noDownloadsYet => 'Chưa có nội dung tải xuống';

  @override
  String get deleteAll => 'Xóa tất cả';

  @override
  String get completed => 'Hoàn thành';

  @override
  String get statusFinished => 'Đã xong';

  @override
  String get statusFailed => 'Thất bại';

  @override
  String get statusCanceled => 'Đã hủy';

  @override
  String get statusPaused => 'Đã tạm dừng';

  @override
  String get language => 'Ngôn ngữ';

  @override
  String get english => 'Tiếng Anh';

  @override
  String get hindi => 'Tiếng Hindi';

  @override
  String get kannada => 'Tiếng Kannada';

  @override
  String get unknown => 'Không xác định';

  @override
  String get on => 'Bật';

  @override
  String get off => 'Tắt';

  @override
  String get resetDataSubtitle =>
      'Xóa cài đặt, mục Đã lưu và lịch sử, giữ lại tiện ích';

  @override
  String get factoryResetSubtitle => 'Xóa toàn bộ dữ liệu, cài đặt và tiện ích';

  @override
  String get developerOptionsSubtitle => 'Công cụ gỡ lỗi & phát nội bộ';

  @override
  String get loading => 'Đang tải…';

  @override
  String get sec => 'giây';

  @override
  String get min => 'phút';

  @override
  String playerRewindSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Tua lùi $count giây',
    );
    return '$_temp0';
  }

  @override
  String playerForwardSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Tua tới $count giây',
    );
    return '$_temp0';
  }

  @override
  String get builtInPlayer => 'Trình phát tích hợp';

  @override
  String get customNotSet => 'Tùy chỉnh (chưa đặt)';

  @override
  String get left => 'trái';

  @override
  String get right => 'phải';

  @override
  String size(int size) {
    return 'Kích thước: $size';
  }

  @override
  String get background => 'Nền';

  @override
  String get customDohUrlLabel => 'URL DoH tùy chỉnh';

  @override
  String get enterCustomDohUrl => 'Nhập URL DoH của riêng bạn';

  @override
  String get resetDataDialogTitle => 'Xóa dữ liệu?';

  @override
  String get resetDataDialogContent =>
      'Thao tác này sẽ xóa Cài đặt, mục Đã lưu và Lịch sử. Các tiện ích đã cài đặt sẽ KHÔNG bị xóa.';

  @override
  String get factoryResetDialogTitle => 'Đặt lại toàn bộ?';

  @override
  String get factoryResetDialogContent =>
      'Thao tác này sẽ xóa TẤT CẢ: mục Đã lưu, Lịch sử, Cài đặt và TOÀN BỘ tiện ích. Thao tác này không thể hoàn tác.';

  @override
  String get synopsis => 'Nội dung tóm tắt';

  @override
  String get noDescription => 'Không có mô tả.';

  @override
  String get videoAlreadyDownloadedPrompt =>
      'Video này đã được tải xuống. Bạn muốn làm gì?';

  @override
  String get playNow => 'Phát ngay';

  @override
  String get upNext => 'Tiếp theo';

  @override
  String get no => 'Không';

  @override
  String get downloadPaused => 'Đã tạm dừng tải xuống';

  @override
  String get downloading => 'Đang tải xuống';

  @override
  String get speed => 'Tốc độ';

  @override
  String get remaining => 'Còn lại';

  @override
  String get resume => 'Tiếp tục';

  @override
  String get pause => 'Tạm dừng';

  @override
  String get subtitles => 'Phụ đề';

  @override
  String get options => 'Tùy chọn';

  @override
  String get noSubtitlesFound => 'Không tìm thấy phụ đề nào';

  @override
  String get playbackSpeed => 'Tốc độ phát';

  @override
  String get resetDelay => 'Đặt lại độ trễ';

  @override
  String get resetToDefault => 'Đặt về mặc định';

  @override
  String get fontSize => 'Cỡ chữ';

  @override
  String get textColor => 'Màu chữ';

  @override
  String get backgroundColor => 'Màu nền';

  @override
  String get searchSubtitleNameHint => 'Tên phụ đề…';

  @override
  String removeRepoConfirm(String repoName) {
    return 'Xóa $repoName?';
  }

  @override
  String get addRepository => 'Thêm kho lưu trữ';

  @override
  String get installed => 'Đã cài đặt';

  @override
  String get repositories => 'Kho lưu trữ';

  @override
  String get install => 'Cài đặt';

  @override
  String installFromThisRepositoryTitle(String pluginName) {
    return 'Cài đặt $pluginName từ kho lưu trữ này?';
  }

  @override
  String installFromThisRepositoryMessage(
    String source,
    String version,
    String repoName,
  ) {
    return 'Bản bạn đang có đến từ $source. Thao tác này sẽ thay bằng phiên bản $version từ $repoName, và từ đó chỉ nhận bản cập nhật từ $repoName.';
  }

  @override
  String get error => 'Lỗi';

  @override
  String get ok => 'Xác nhận';

  @override
  String get movies => 'Phim điện ảnh';

  @override
  String get series => 'Phim bộ';

  @override
  String get anime => 'Anime';

  @override
  String get liveStreams => 'TV trực tiếp';

  @override
  String get debug => 'GỠ LỖI';

  @override
  String get startOver => 'Bắt đầu lại';

  @override
  String get goBack => 'Quay lại';

  @override
  String get restartApp => 'Khởi động lại ứng dụng';

  @override
  String get resolving => 'Đang giải quyết…';

  @override
  String get downloaded => 'Đã tải';

  @override
  String get download => 'Tải xuống';

  @override
  String get streamUrl => 'URL luồng';

  @override
  String get play => 'Phát';

  @override
  String pausedAt(String time) {
    return 'Tạm dừng tại $time';
  }

  @override
  String get confirmClearHistory =>
      'Bạn có chắc muốn xóa toàn bộ lịch sử xem không?';

  @override
  String seasonWithNumber(Object number) {
    return 'Mùa $number';
  }

  @override
  String get starting => 'Đang khởi động…';

  @override
  String percentWatched(int percent) {
    return 'Đã xem $percent%';
  }

  @override
  String get sub => 'Phụ đề';

  @override
  String get dub => 'Lồng tiếng';

  @override
  String playEpisode(String label, Object season, Object episode) {
    return '$label M$season T$episode';
  }

  @override
  String playEpisodeOnly(String label, int episode) {
    return '$label T$episode';
  }

  @override
  String get debugTools => 'Công cụ gỡ lỗi';

  @override
  String get playLocalVideo => 'Phát video cục bộ';

  @override
  String get playLocalVideoSubtitle => 'Phát bất kỳ video nào từ thiết bị';

  @override
  String get streamUrlSubtitle => 'Phát từ URL mạng';

  @override
  String get streamTorrent => 'Phát torrent';

  @override
  String get streamTorrentSubtitle => 'Chọn tệp torrent cục bộ để phát';

  @override
  String get enterVideoUrlHint => 'Nhập URL video (http, magnet, v.v.)';

  @override
  String get networkStream => 'Luồng mạng';

  @override
  String removedFromHistory(String title) {
    return 'Đã xóa $title khỏi lịch sử';
  }

  @override
  String get custom => 'Tùy chỉnh';

  @override
  String get removeFromHistory => 'Xóa khỏi lịch sử';

  @override
  String get live => 'TRỰC TIẾP';

  @override
  String get volume => 'Âm lượng';

  @override
  String get decrease => 'Giảm';

  @override
  String get increase => 'Tăng';

  @override
  String get brightness => 'Độ sáng';

  @override
  String get fit => 'Vừa vặn';

  @override
  String get zoom => 'Thu phóng';

  @override
  String get stretch => 'Kéo giãn';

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
    return 'Chọn nguồn cho $playerName';
  }

  @override
  String get goToExtensions => 'Đi tới các tiện ích mở rộng';

  @override
  String get availableSources => 'Nguồn khả dụng';

  @override
  String get seasons => 'Mùa';

  @override
  String get episodes => 'Tập';

  @override
  String get selectSourceToPlay =>
      'Chọn một nguồn trong “Nguồn khả dụng” để phát.';

  @override
  String episodeCountOnly(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString tập',
    );
    return '$_temp0';
  }

  @override
  String get noEpisodesFound => 'Không tìm thấy tập nào';

  @override
  String get local => 'Nội bộ';

  @override
  String get remote => 'Từ xa';

  @override
  String get torrent => 'Torrent';

  @override
  String get unlock => 'Mở khóa';

  @override
  String get lock => 'Khóa';

  @override
  String get sources => 'Nguồn';

  @override
  String get tracks => 'Âm thanh & phụ đề';

  @override
  String get content => 'Nội dung';

  @override
  String get stats => 'Thống kê';

  @override
  String get resize => 'Thay đổi kích thước';

  @override
  String get next => 'Tiếp theo';

  @override
  String get previous => 'Tập trước';

  @override
  String get pip => 'PiP';

  @override
  String get rotate => 'Xoay';

  @override
  String get windowed => 'Cửa sổ';

  @override
  String get fullscreen => 'Toàn màn hình';

  @override
  String get movieDetails => 'Chi tiết phim';

  @override
  String get showDetails => 'Chi tiết phim bộ';

  @override
  String get tagline => 'Khẩu hiệu';

  @override
  String get status => 'Trạng thái';

  @override
  String get releaseDate => 'Ngày phát hành';

  @override
  String get firstAirDate => 'Ngày phát sóng đầu tiên';

  @override
  String get originalLanguage => 'Ngôn ngữ gốc';

  @override
  String get originCountry => 'Quốc gia gốc';

  @override
  String get budgetLabel => 'Ngân sách';

  @override
  String get revenueLabel => 'Doanh thu';

  @override
  String get paused => 'Đã tạm dừng';

  @override
  String get watched => 'Đã xem';

  @override
  String get watching => 'Đang xem';

  @override
  String get lastWatched => 'Xem lần cuối';

  @override
  String get movie => 'Phim điện ảnh';

  @override
  String get director => 'Đạo diễn';

  @override
  String get creator => 'Người sáng tạo';

  @override
  String get showMore => 'Xem thêm';

  @override
  String get showLess => 'Thu gọn';

  @override
  String get viewAll => 'Xem tất cả';

  @override
  String get serverError => 'Lỗi máy chủ. Vui lòng thử lại sau.';

  @override
  String get generalError => 'Đã xảy ra lỗi.';

  @override
  String get skip => 'Bỏ qua';

  @override
  String get skipIntro => 'Bỏ qua giới thiệu';

  @override
  String get skipOutro => 'Bỏ qua kết thúc';

  @override
  String get skipRecap => 'Bỏ qua tóm tắt';

  @override
  String get goLive => 'Xem trực tiếp';

  @override
  String get dismiss => 'Bỏ qua';

  @override
  String get trying => 'Đang thử';

  @override
  String get failed => 'Thất bại';

  @override
  String get selected => 'Đã chọn';

  @override
  String get playing => 'Đang phát';

  @override
  String get pending => 'Đang chờ';

  @override
  String get openSubtitles => 'OpenSubtitles';

  @override
  String get subDl => 'SubDL';

  @override
  String get subSource => 'SubSource';

  @override
  String get unmeteredQualityPreference =>
      'Ưu tiên chất lượng Wi-Fi & mạng dây';

  @override
  String get mobileQualityPreference => 'Ưu tiên chất lượng di động';

  @override
  String get anyNoPreference => 'Bất kỳ (không ưu tiên)';

  @override
  String get accounts => 'Tài khoản';

  @override
  String get connectionFailed => 'Kết nối thất bại';

  @override
  String get username => 'Tên người dùng';

  @override
  String get password => 'Mật khẩu';

  @override
  String get apiKey => 'Mã API';

  @override
  String get email => 'Email';

  @override
  String get openSubtitlesAuthSubtitle =>
      'Nhập thông tin đăng nhập của bạn để có giới hạn cao hơn và phụ đề không quảng cáo.';

  @override
  String get subDlAuthSubtitle =>
      'Nhập mã API SubDL của bạn, hoặc lấy mã bằng thông tin đăng nhập bên dưới.';

  @override
  String get subSourceAuthSubtitle =>
      'SubSource dùng được ngay, nhưng bạn có thể thêm mã API chính thức của riêng mình thay cho mã mặc định để ổn định hơn.';

  @override
  String get qualityNotGuaranteed =>
      'Chất lượng không được đảm bảo. Các nguồn được sắp xếp theo lựa chọn này, và nguồn có nhiều chất lượng sẽ phát ở chất lượng này hoặc mức gần nhất bên dưới. Việc phát phụ thuộc vào những gì nhà cung cấp thực sự có.';

  @override
  String get keepSourcesOriginalOrder => 'Giữ nguyên thứ tự ban đầu của nguồn';

  @override
  String get openLink => 'Mở liên kết';

  @override
  String get diagnostics => 'Chẩn đoán';

  @override
  String get viewLogs => 'Xem nhật ký';

  @override
  String get viewLogsSubtitle => 'Xem hoạt động và lỗi ứng dụng';

  @override
  String get clearCache => 'Xóa bộ nhớ đệm hình ảnh và video';

  @override
  String get clearCacheSubtitle =>
      'Giải phóng dung lượng mà bộ nhớ đệm hình ảnh và video đang chiếm';

  @override
  String get clearCacheDialogTitle => 'Xóa bộ nhớ đệm?';

  @override
  String get clearCacheDialogContent =>
      'Thao tác này sẽ xóa hình ảnh và tệp video trong bộ nhớ đệm. Nội dung tải xuống, cài đặt, lịch sử và tiện ích của bạn được giữ lại.';

  @override
  String get clearCacheNow => 'Xóa bộ nhớ đệm';

  @override
  String get cacheCleared => 'Đã xóa bộ nhớ đệm';

  @override
  String get calculating => 'Đang tính…';

  @override
  String get playerControls => 'Nút điều khiển trình phát';

  @override
  String get playerControlsSubtitle =>
      'Hiện hoặc ẩn các nút điều khiển trong trình phát';

  @override
  String get showPip => 'Nút hình trong hình';

  @override
  String get showResize => 'Nút thay đổi kích thước';

  @override
  String get showRotate => 'Nút xoay';

  @override
  String get showPlaybackSpeed => 'Nút tốc độ phát';

  @override
  String get showVolume => 'Nút âm lượng';

  @override
  String get showEpisodeNavigation => 'Nút tập trước / tập tiếp theo';

  @override
  String get playerNothingToPlay => 'Không có gì để phát.';

  @override
  String playerCouldNotLoadSources(String error) {
    return 'Không thể tải nguồn: $error';
  }

  @override
  String get playerResolutionCancelled => 'Đã hủy.';

  @override
  String get playerNoStreamsFound => 'Không tìm thấy nguồn nào.';

  @override
  String get playerDrmWidevine =>
      'Nguồn này dùng Widevine DRM, cần một mô-đun cấp phép mà trình phát này không có.';

  @override
  String get playerDrmPlayReady =>
      'Nguồn này dùng PlayReady DRM, cần một mô-đun cấp phép mà trình phát này không có.';

  @override
  String get playerDrmLicenceServer =>
      'Nguồn này cần khóa giải mã từ máy chủ cấp phép, nhưng máy chủ không cung cấp khóa nào dùng được.';

  @override
  String get playerDrmUnknown =>
      'Nguồn này đã được mã hóa và không có khóa giải mã nào dùng được.';

  @override
  String playerPlaybackFailed(String error) {
    return 'Phát thất bại: $error';
  }

  @override
  String playerNoSourcesPlayable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Không nguồn nào trong $count nguồn phát được.',
      one: 'Nguồn duy nhất không phát được.',
    );
    return '$_temp0';
  }

  @override
  String playerNoSourcesPlayableWithReason(int count, String reason) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Không nguồn nào trong $count nguồn phát được – $reason',
      one: 'Nguồn duy nhất không phát được – $reason',
    );
    return '$_temp0';
  }

  @override
  String get playerPreparingTorrent => 'Đang chuẩn bị torrent…';

  @override
  String playerTorrentPeers(
    int connected,
    int total,
    String speed,
    String loaded,
  ) {
    return '$connected/$total peer · $speed · đã tải $loaded';
  }

  @override
  String get playerReasonTorrentNotPrepared => 'không thể chuẩn bị torrent';

  @override
  String get playerReasonNoPlayableAddress =>
      'nguồn không có địa chỉ phát được';

  @override
  String get playerReasonLiveFeedDropped => 'luồng trực tiếp liên tục bị ngắt';

  @override
  String get playerReasonStreamEndedEarly => 'video kết thúc quá sớm';

  @override
  String get playerReasonPlaybackError => 'lỗi phát';

  @override
  String get playerReasonSourceStoppedResponding => 'nguồn ngừng phản hồi';

  @override
  String get playerReasonSourceNeverStarted => 'nguồn không bắt đầu phát';

  @override
  String get playerReasonNetworkDropped => 'mất kết nối mạng';

  @override
  String get playerSourceReachable => 'Kết nối được';

  @override
  String get playerReasonStreamEndedBeforePlaying =>
      'video kết thúc trước khi phát';

  @override
  String playerFinished(String title) {
    return 'Bạn đã xem xong “$title”';
  }

  @override
  String get playerReconnecting => 'Đang kết nối lại…';

  @override
  String get playerWaitingForNetwork => 'Đang chờ mạng…';

  @override
  String get torrentStats => 'Thống kê torrent';

  @override
  String get original => 'Nguyên gốc';

  @override
  String playerTrackNumber(int id) {
    return 'Bản $id';
  }

  @override
  String get subtitleDelay => 'Độ trễ phụ đề';

  @override
  String get playerSourceRestoredPrevious =>
      'Nguồn đó không phát được. Đã quay lại nguồn trước.';

  @override
  String get playerTorrentFileNotReady => 'Tệp đó chưa sẵn sàng để phát.';

  @override
  String get torrentFiles => 'Các tệp trong torrent';

  @override
  String get audio => 'Âm thanh';

  @override
  String get noAudioTracksReported => 'Không nhận được kênh âm thanh nào';

  @override
  String get loadSubtitleFile => 'Mở tệp phụ đề';

  @override
  String get searchSubtitlesOnline => 'Tìm trực tuyến';

  @override
  String get subtitleLanguage => 'Ngôn ngữ phụ đề';

  @override
  String subtitleSearchFailed(String error) {
    return 'Tìm kiếm thất bại: $error';
  }

  @override
  String get subtitleSearchPrompt => 'Nhập tên phim để tìm phụ đề.';

  @override
  String get noSubtitlesFoundTryAnother =>
      'Không tìm thấy phụ đề. Hãy thử tên hoặc ngôn ngữ khác, hoặc kiểm tra kết nối.';

  @override
  String get seedsPeers => 'Seed / Peer';

  @override
  String get subtitleAppearanceNote =>
      'Thay đổi có hiệu lực ngay. Khi đang phát video, bạn cũng có thể đổi trong mục Kiểu phụ đề, ở tab Phụ đề của trình phát.';

  @override
  String get textSize => 'Cỡ chữ';

  @override
  String get subtitleTextColour => 'Màu chữ';

  @override
  String get resetSubtitleAppearance => 'Đặt lại kiểu phụ đề';

  @override
  String get resetSubtitleAppearanceSubtitle => 'Trở về chữ trắng, cỡ 22';

  @override
  String get subtitlePreviewSample => 'Trăm năm trong cõi người ta';

  @override
  String get colorWhite => 'Trắng';

  @override
  String get colorYellow => 'Vàng';

  @override
  String get colorCyan => 'Xanh lơ';

  @override
  String get colorGreen => 'Xanh lá';

  @override
  String get colorMagenta => 'Hồng cánh sen';

  @override
  String get colorRed => 'Đỏ';

  @override
  String get colorBlack => 'Đen';

  @override
  String get colorDarkGrey => 'Xám đậm';

  @override
  String get subtitleStyle => 'Kiểu phụ đề';

  @override
  String get subtitleBackgroundOpacity => 'Độ mờ của nền';

  @override
  String get subtitleOutline => 'Viền';

  @override
  String get subtitleOutlineNone => 'Không có';

  @override
  String get subtitleOutlineThin => 'Mảnh';

  @override
  String get subtitleOutlineNormal => 'Bình thường';

  @override
  String get subtitleOutlineThick => 'Dày';

  @override
  String get subtitlePosition => 'Vị trí';

  @override
  String get subtitlePositionBottom => 'Dưới cùng';

  @override
  String subtitlePositionRaised(int percent) {
    return '+$percent%';
  }

  @override
  String get subtitleBold => 'In đậm';

  @override
  String get subtitleFont => 'Phông chữ';

  @override
  String get subtitleFontDefault => 'Mặc định';

  @override
  String get subtitleFontSerif => 'Có chân';

  @override
  String get subtitleFontMonospace => 'Đơn cách';

  @override
  String get subtitleTextOpacity => 'Độ mờ của chữ';

  @override
  String subtitlePercent(int percent) {
    return '$percent%';
  }

  @override
  String get subtitleEncoding => 'Bảng mã';

  @override
  String get subtitleEncodingAuto => 'Tự động';

  @override
  String get subtitleEncodingCentralEuropean => 'Trung Âu';

  @override
  String get subtitleEncodingCyrillic => 'Kirin';

  @override
  String get subtitleEncodingWestern => 'Phương Tây';

  @override
  String get subtitleEncodingGreek => 'Tiếng Hy Lạp';

  @override
  String get subtitleEncodingTurkish => 'Tiếng Thổ Nhĩ Kỳ';

  @override
  String get subtitleEncodingHebrew => 'Tiếng Do Thái';

  @override
  String get subtitleEncodingArabic => 'Tiếng Ả Rập';

  @override
  String get subtitleEncodingBaltic => 'Baltic';

  @override
  String get subtitleEncodingVietnamese => 'Tiếng Việt';

  @override
  String get stepperDecrease => 'Giảm';

  @override
  String get stepperIncrease => 'Tăng';

  @override
  String get playerNowPlaying => 'Đang phát';

  @override
  String get playerQualityFilterDropped =>
      'Không nguồn nào khớp với chất lượng ưu tiên, nên tất cả nguồn đều được liệt kê.';

  @override
  String playerSeeders(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count seeder',
    );
    return '$_temp0';
  }

  @override
  String get playerFiles => 'Tệp';

  @override
  String playerSeasonEpisode(int season, int episode) {
    return 'M$season T$episode';
  }

  @override
  String playerEpisodeNumber(int episode) {
    return 'T$episode';
  }

  @override
  String playerRuntimeMinutes(int count) {
    return '$count phút';
  }

  @override
  String get audioDelay => 'Độ trễ âm thanh';

  @override
  String get subtitleSearchTitleFallback =>
      'Không có kết quả nào theo ID của nội dung này. Đang hiện kết quả theo tên.';

  @override
  String get subtitleSearchSeasonFallback =>
      'Không có phụ đề cho tập này. Đây là phụ đề của cả mùa, nên hãy xem số tập trong tên tệp.';

  @override
  String get sourcesSearching => 'Đang tìm trong các scraper…';

  @override
  String get sourcesEmptyFiltered =>
      'Không nguồn nào khớp với bộ lọc hiện tại.';

  @override
  String get sourcesEmptyAllFailed =>
      'Tất cả scraper đều thất bại. Kiểm tra kết nối hoặc cập nhật scraper.';

  @override
  String sourcesEmptySomeFailed(int failed, int total) {
    return 'Không tìm thấy nguồn nào. $failed/$total scraper thất bại.';
  }

  @override
  String get sourcesEmptyNothingFound =>
      'Không scraper nào của bạn có tựa đề này.';

  @override
  String get subtitleDefault => 'Phụ đề mặc định';

  @override
  String get subtitleDefaultAuto => 'Tự động';

  @override
  String get subtitleDefaultAutoDetail =>
      'Video bắt đầu với phụ đề mà nguồn chọn, ưu tiên ngôn ngữ phụ đề của bạn nếu nguồn có.';

  @override
  String get subtitleDefaultOffDetail =>
      'Video bắt đầu không có phụ đề. Bạn vẫn có thể bật phụ đề trong menu Phụ đề của trình phát.';

  @override
  String get audioLanguage => 'Ngôn ngữ âm thanh';

  @override
  String get audioLanguageAuto => 'Tự động';

  @override
  String get audioLanguageAutoDetail =>
      'Video bắt đầu với âm thanh mà nguồn chọn.';

  @override
  String get networkBuffer => 'Bộ đệm mạng';

  @override
  String playerGettingLinks(String plugin) {
    return 'Đang lấy nguồn từ $plugin…';
  }

  @override
  String get playerSourceChecking => 'Đang kiểm tra…';

  @override
  String get playerSourceOpening => 'Đang mở…';

  @override
  String get playerSourceNotChecked => 'Chưa kiểm tra';

  @override
  String get playerReasonNoAnswer => 'liên kết không phản hồi';

  @override
  String get playerSourceUnplayable => 'Không phát được';

  @override
  String get playerSourceCannotSeek => 'Không tua được';

  @override
  String get playerSourceNotVideo => 'Không phải video';

  @override
  String get nuvioPlugins => 'Plugin Nuvio';

  @override
  String get stremioAddons => 'Add-on Stremio';

  @override
  String get addonSourcesSearchTooltip => 'Tìm trong các nguồn';

  @override
  String get addonSourcesCloseSearchTooltip => 'Đóng tìm kiếm';

  @override
  String get addonSourcesSearchHint => 'Add-on, nhà cung cấp, chất lượng…';

  @override
  String get cloudStream => 'CloudStream';

  @override
  String get searchTagSkyStream => 'SkyStream';

  @override
  String get searchTagStremio => 'Stremio';

  @override
  String get searchTagNuvio => 'Nuvio';

  @override
  String get cloudStreamExtensions => 'Tiện ích CloudStream';

  @override
  String get cloudStreamExtensionsSubtitle =>
      'Cài đặt và quản lý tiện ích CloudStream (.cs3)';

  @override
  String get cloudStreamOn =>
      'Nhà cung cấp từ các tiện ích đã cài đặt xuất hiện trên Trang chủ, trong tìm kiếm và trong danh sách nhà cung cấp.';

  @override
  String get cloudStreamOff =>
      'Đang tắt: các tiện ích CloudStream không được tải, và nhà cung cấp từ các tiện ích đó bị ẩn ở mọi nơi. Không có gì bị gỡ cài đặt.';

  @override
  String cloudStreamUpdatesAvailable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Có $count bản cập nhật',
    );
    return '$_temp0';
  }

  @override
  String get cloudStreamRemove => 'Xóa';

  @override
  String cloudStreamProviders(String names) {
    return 'Nhà cung cấp: $names';
  }

  @override
  String get cloudStreamUpdate => 'Cập nhật';

  @override
  String cloudStreamUninstalled(String name) {
    return 'Đã gỡ $name';
  }

  @override
  String get clearanceVerify => 'Xác minh';

  @override
  String checksCheckingAll(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Đang tự động xác minh với $count trang web…',
    );
    return '$_temp0';
  }

  @override
  String checksNeedYou(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count trang web cần bạn xác minh',
    );
    return '$_temp0';
  }

  @override
  String checksCleared(int count) {
    return '$count đã xác minh';
  }

  @override
  String checksChecking(int count) {
    return '$count đang xác minh';
  }

  @override
  String checksFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count không xác minh được',
    );
    return '$_temp0';
  }

  @override
  String checksOpening(String site) {
    return 'Đang mở trang xác minh của $site…';
  }

  @override
  String get checksVerifyAll => 'Xác minh tất cả';

  @override
  String get checksShow => 'Hiện các trang web';

  @override
  String get checksHide => 'Ẩn các trang web';

  @override
  String get checkStateNeedsYou => 'Cần bạn xác minh nhanh';

  @override
  String get checkStateCleared => 'Đã xác minh';

  @override
  String get checkStateSearchingAgain => 'Đã xác minh · đang tìm lại…';

  @override
  String get checkStateUnreachable => 'Không thể truy cập trang web';

  @override
  String get checkStateBlocked =>
      'Bị trang web chặn; hãy thử khi không dùng VPN';

  @override
  String checkStateSentElsewhere(String host) {
    return 'Trình duyệt bị chuyển đến $host; tiện ích có thể cần cập nhật';
  }

  @override
  String get checkStateStillNotCleared => 'Vẫn chưa xác minh được';

  @override
  String get checkStateOutdated =>
      'Cập nhật Android System WebView để qua bước xác minh của trang web này';

  @override
  String get checkStateTooOld =>
      'Trình duyệt của thiết bị này quá cũ để qua bước xác minh của trang web này';

  @override
  String get checkStateIneffective =>
      'Đã xác minh xong, nhưng trang web này vẫn từ chối SkyStream. Hãy thử lại sau vài phút.';

  @override
  String get checkStateKeepsAsking =>
      'Trang web này liên tục yêu cầu xác minh. Hãy thử lại sau, hoặc khi không dùng VPN.';

  @override
  String get checkUpdateWebView => 'Cập nhật';

  @override
  String get checkAskAgain => 'Cho phép tự mở';

  @override
  String get checkQuietNote => 'Sẽ không tự mở';

  @override
  String checkMovedFrom(String site) {
    return 'chuyển từ $site';
  }

  @override
  String get checkCloudStreamExtension => 'Một tiện ích CloudStream';

  @override
  String checkLineChecking(String site, int seconds) {
    return 'Đang tự động xác minh với $site… $seconds giây';
  }

  @override
  String checkLineNeedsYou(String site) {
    return '$site cần bạn xác minh nhanh';
  }

  @override
  String get extensionSheetCantShow => 'SkyStream chưa hiển thị được phần này.';

  @override
  String get extensionSheetClose => 'Đóng';

  @override
  String get extensionSheetForceClose => 'Buộc đóng';

  @override
  String get extensionSheetMore => 'Tùy chọn khác';

  @override
  String extensionSheetError(String error) {
    return 'Tiện ích gặp lỗi: $error';
  }

  @override
  String get extensionSheetFieldHint => 'Nhập vào đây';

  @override
  String get extensionCopied => 'Đã sao chép';

  @override
  String get extensionOpenLink => 'Mở liên kết';

  @override
  String get swipeAgainToBoost => 'Vuốt lên lần nữa để vượt quá 100%';

  @override
  String get showStatusOngoing => 'Đang phát sóng';

  @override
  String get showStatusCompleted => 'Đã hoàn thành';

  @override
  String get comingSoon => 'Sắp ra mắt';

  @override
  String episodeAirsOn(String date) {
    return 'Phát sóng $date';
  }

  @override
  String seasonNumberAndName(Object number, String name) {
    return 'Phần $number: $name';
  }

  @override
  String castLine(String names) {
    return 'Diễn viên: $names';
  }

  @override
  String get actorRoleMain => 'Chính';

  @override
  String get actorRoleSupporting => 'Phụ';

  @override
  String get actorRoleBackground => 'Quần chúng';

  @override
  String get playerQuality => 'Chất lượng';

  @override
  String get playerQualityAuto => 'Tự động';

  @override
  String playerQualityAutoPlaying(String height) {
    return 'Tự động · $height';
  }

  @override
  String get networkBufferAuto => 'Tự động (khuyên dùng)';

  @override
  String get networkBufferAutoHint =>
      'Được định cỡ cho từng video theo tốc độ bit của nó và bộ nhớ của thiết bị này.';

  @override
  String get devQoeLog => 'Nhật ký QoE';

  @override
  String get devQoeLogSubtitle => 'Ghi thời gian phát vào nhật ký ứng dụng';

  @override
  String get playerGoLive => 'Đến trực tiếp';

  @override
  String playerBehindLive(String time) {
    return 'Chậm $time so với trực tiếp';
  }

  @override
  String devDisplayReadout(int width, int height, String ratio) {
    return 'Màn hình: $width × $height dp ở $ratio×';
  }

  @override
  String get windowMinimize => 'Thu nhỏ';

  @override
  String get windowMaximize => 'Phóng to';

  @override
  String get windowRestore => 'Khôi phục';

  @override
  String get windowStayOnTop => 'Ghim trên cùng';

  @override
  String get menuWindow => 'Cửa sổ';

  @override
  String get menuStayOnTop => 'Ghim trên cùng';

  @override
  String get menuDisableStayOnTop => 'Bỏ ghim trên cùng';

  @override
  String get migrationTitle => 'Đang cập nhật thư viện của bạn';

  @override
  String get migrationBody =>
      'Việc này chỉ diễn ra một lần sau khi cập nhật. Lịch sử, mục Đã lưu, nội dung tải xuống và cài đặt của bạn đều được chuyển sang.';

  @override
  String migrationProgress(int step, int steps) {
    return 'Bước $step trên $steps';
  }

  @override
  String get migrationStalled =>
      'Hai lần gần đây, việc cập nhật thư viện của bạn chưa hoàn tất.';

  @override
  String get storageNewerTitle =>
      'Thư viện này thuộc phiên bản SkyStream mới hơn';

  @override
  String get storageNewerBody =>
      'Hãy cài đặt SkyStream mới nhất để mở thư viện. Không có gì trên thiết bị này bị thay đổi.';

  @override
  String get safeStartNotice =>
      'SkyStream đã khởi động không kèm tiện ích sau hai lần khởi động thất bại.';

  @override
  String get extensionsOffThisLaunch =>
      'Tiện ích đang tắt trong lần mở này vì ứng dụng đã không khởi động đúng cách. Lần sau, tiện ích sẽ được tải lại.';

  @override
  String get checkForUpdates => 'Kiểm tra bản cập nhật';

  @override
  String get addAddon => 'Thêm add-on';

  @override
  String get switchOn => 'Bật';

  @override
  String get switchOff => 'Tắt';

  @override
  String get catalogLastCheckFailed => 'Lần kiểm tra gần nhất thất bại';

  @override
  String get catalogErrorNotARepository =>
      'Địa chỉ đó không phải là kho lưu trữ';

  @override
  String get catalogErrorUnreachable => 'Không kết nối được';

  @override
  String get catalogErrorNeedsPerson =>
      'Trang web yêu cầu xác minh: hãy mở trang và hoàn tất xác minh';

  @override
  String get catalogErrorTooLarge => 'Quá lớn để tải';

  @override
  String get catalogErrorBadArchive =>
      'Tệp tải xuống không phải là plugin dùng được';

  @override
  String get catalogErrorIncompatible =>
      'Không hoạt động với phiên bản ứng dụng này';

  @override
  String get catalogErrorAlreadyAdded => 'Đã được thêm trước đó';

  @override
  String get catalogErrorSystemOff => 'Hãy bật CloudStream trước';

  @override
  String get catalogErrorNotListed =>
      'Không còn trong danh sách của kho lưu trữ';

  @override
  String get catalogErrorNameClash => 'Có hai scraper trùng tên tệp';

  @override
  String get catalogErrorUnexpected => 'Đã xảy ra lỗi';

  @override
  String get repositoryGeneric => 'Kho lưu trữ';

  @override
  String get addonGeneric => 'Add-on';

  @override
  String extensionsNewRepositoriesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count kho lưu trữ mới',
    );
    return '$_temp0';
  }

  @override
  String get searchNoExtensions => 'Hãy thêm tiện ích để tìm kiếm';

  @override
  String get searchSectionLoadFailed => 'Không tải được';

  @override
  String get extensionFailedTimeout => 'Mất quá nhiều thời gian để phản hồi';

  @override
  String get extensionFailedCheck => 'Trang web yêu cầu xác minh';

  @override
  String get extensionFailedOffline => 'Không thể kết nối';

  @override
  String get extensionCutShort => 'Đã dừng trước khi phản hồi';

  @override
  String get titleMissing =>
      'Tiện ích của nội dung này chưa được cài đặt hoặc đang tắt';

  @override
  String get titleExtensionFailed => 'Không thể tải tiện ích của nội dung này';

  @override
  String get titleWaiting => 'Đang chờ tiện ích của nội dung này tải xong';

  @override
  String get titleNotDescribed =>
      'Không add-on nào có thông tin về nội dung này';

  @override
  String get noStreamsFound => 'Không tìm thấy nguồn nào';

  @override
  String get checkingDebrid => 'Đang kiểm tra debrid…';

  @override
  String get titleNeedsTmdbKey => 'Nội dung này cần mã API TMDB';

  @override
  String get titleTmdbKeyRefused => 'TMDB từ chối mã API';

  @override
  String get titleNoDetails => 'Không có thông tin chi tiết cho nội dung này';

  @override
  String get titleNotLinked =>
      'Anime này chưa được liên kết với TMDB nên không thể tìm nguồn';

  @override
  String get gridEmpty => 'Không có gì để hiển thị';

  @override
  String get gridLoadFailed => 'Không thể tải danh sách này';

  @override
  String get gridMoreFailed => 'Không thể tải thêm';

  @override
  String get gridUnavailable => 'Danh sách này không khả dụng';

  @override
  String get chooseProvider => 'Chọn nhà cung cấp';

  @override
  String get homeFirstRunTitle => 'Thêm nhà cung cấp để bắt đầu xem';

  @override
  String get homeFirstRunBody =>
      'SkyStream không có sẵn nội dung nào. Nội dung đến từ nhà cung cấp, trong các kho lưu trữ mà bạn thêm.';

  @override
  String get homeStepAddRepository => 'Thêm một kho lưu trữ';

  @override
  String get homeStepInstallProvider => 'Cài đặt một nhà cung cấp';

  @override
  String get homeSelectBody =>
      'Chọn một nhà cung cấp cho Trang chủ, hoặc cài đặt thêm trong Tiện ích mở rộng.';

  @override
  String get homeNothingTitle => 'Trang chủ đang trống';

  @override
  String get homeNothingBody =>
      'Chưa có nhà cung cấp nào hiển thị ở đây. Hãy chọn một nhà cung cấp, hoặc tìm nội dung trong Khám phá.';

  @override
  String get exploreTitles => 'Khám phá nội dung';

  @override
  String homeUnavailableTitle(String provider) {
    return '$provider không khả dụng';
  }

  @override
  String get homeUnavailableBody =>
      'Nhà cung cấp này có thể đã bị gỡ, bị tắt hoặc không tải được. Trang chủ vẫn giữ lựa chọn này.';

  @override
  String homeLoadFailedTitle(String provider) {
    return 'Không thể tải $provider';
  }

  @override
  String get youreOffline => 'Bạn đang ngoại tuyến';

  @override
  String get wifiSignInTitle => 'Wi-Fi này yêu cầu đăng nhập';

  @override
  String get wifiSignInBody => 'Bạn cần đăng nhập thì mới tải được nội dung.';

  @override
  String get wifiSignInOpen => 'Đăng nhập Wi-Fi';

  @override
  String get wifiSignInNotOpened =>
      'Không thể mở trang đăng nhập. Hãy mở cài đặt Wi-Fi của thiết bị.';

  @override
  String homeProviderEmpty(String provider) {
    return '$provider không có gì để hiển thị';
  }

  @override
  String get homeOfflineSaved => 'Ngoại tuyến · đang hiện nội dung lần trước';

  @override
  String get homeUpdateFailedSaved =>
      'Không thể cập nhật · đang hiện nội dung lần trước';

  @override
  String get homeOneProviderAtATime =>
      'Trang chủ chỉ hiển thị một nhà cung cấp mỗi lần';

  @override
  String get homeShowNothing => 'Không hiển thị gì trên Trang chủ';

  @override
  String get searchProviders => 'Tìm nhà cung cấp';

  @override
  String get addToBookmarks => 'Thêm vào Đã lưu';

  @override
  String get removeFromBookmarks => 'Xóa khỏi Đã lưu';

  @override
  String get bookmarkAddFailed => 'Không thể thêm vào Đã lưu';

  @override
  String get moreOptions => 'Tùy chọn khác';

  @override
  String get keyHintEnter => 'Enter';

  @override
  String get keyHintDelete => 'Del';

  @override
  String homeSlidePosition(int number, int count) {
    return '$number trên $count';
  }

  @override
  String get homePauseSlideshow => 'Tạm dừng trình chiếu';

  @override
  String get homePlaySlideshow => 'Tiếp tục trình chiếu';

  @override
  String get homeMoreInfo => 'Thông tin thêm';

  @override
  String get viewDetailsAction => 'Xem chi tiết';

  @override
  String get clearWatchHistoryTitle => 'Xóa lịch sử xem?';

  @override
  String get clearWatchHistoryBody =>
      'Thao tác này sẽ xóa mọi nội dung bạn đã xem khỏi Lịch sử và Tiếp tục xem. Mục Đã lưu và nội dung tải xuống được giữ lại.';

  @override
  String homeMinutesLeft(int minutes) {
    return 'Còn $minutes phút';
  }

  @override
  String get homeLiveChannel => 'Kênh trực tiếp';

  @override
  String get removeFromHistoryAction => 'Xóa khỏi lịch sử';

  @override
  String get removeFromTraktAction => 'Xóa khỏi Trakt';

  @override
  String get syncedFromTrakt => 'Đã đồng bộ từ Trakt';

  @override
  String removeFromTraktTitle(String title) {
    return 'Xóa “$title” khỏi Trakt?';
  }

  @override
  String get removeFromTraktBody =>
      'Thao tác này sẽ xóa tiến độ xem khỏi tài khoản Trakt của bạn, trên mọi thiết bị đồng bộ với tài khoản đó. Lịch sử trên thiết bị này được giữ lại.';

  @override
  String get syncedRemoveFailed => 'Không thể xóa khỏi Trakt';

  @override
  String searchResultsFor(String query) {
    return 'Kết quả cho “$query”';
  }

  @override
  String get searchScopeAll => 'Tất cả nhà cung cấp';

  @override
  String searchOnlyProvider(String provider) {
    return 'Chỉ $provider';
  }

  @override
  String get searchClearQuery => 'Xóa tìm kiếm';

  @override
  String get searchChipPending => '…';

  @override
  String get searchChipNone => '· không có';

  @override
  String get searchChipFailed => 'lỗi';

  @override
  String get searchChipFailedRetry => 'lỗi · Thử lại';

  @override
  String searchChipCutShortRetry(int count) {
    return '$count · Thử lại';
  }

  @override
  String searchChipLabelResults(String provider, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count kết quả',
    );
    return '$provider, $_temp0';
  }

  @override
  String searchChipLabelSearching(String provider) {
    return '$provider, đang tìm kiếm';
  }

  @override
  String searchChipLabelNone(String provider) {
    return '$provider, không tìm thấy gì';
  }

  @override
  String searchChipLabelFailed(String provider) {
    return '$provider, không tìm kiếm được';
  }

  @override
  String searchChipLabelFailedRetry(String provider) {
    return '$provider, không tìm kiếm được. Thử lại';
  }

  @override
  String searchChipLabelCutShortRetry(String provider, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count kết quả',
    );
    return '$provider, $_temp0 đến lúc này. Thử lại';
  }

  @override
  String searchSectionResults(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count kết quả',
    );
    return '$_temp0';
  }

  @override
  String get searchTypeLive => 'Trực tiếp';

  @override
  String searchHitCaption(String type, String year) {
    return '$type · $year';
  }

  @override
  String get searchIdleTitle => 'Tìm trong các nhà cung cấp của bạn';

  @override
  String searchNoResultsFor(String query) {
    return 'Không có kết quả cho “$query”';
  }

  @override
  String get searchAllProviders => 'Tìm ở mọi nhà cung cấp';

  @override
  String get searchFailedTitle => 'Tìm kiếm không thành công';

  @override
  String get searchSuggestions => 'Gợi ý';

  @override
  String get searchClearRecents => 'Xóa';

  @override
  String get searchClearRecentsTitle => 'Xóa các tìm kiếm gần đây?';

  @override
  String get searchClearRecentsBody =>
      'Các tìm kiếm này cũng bị xóa khỏi phần tìm kiếm trong Khám phá.';

  @override
  String searchFillSuggestion(String title) {
    return 'Đưa “$title” vào ô tìm kiếm';
  }

  @override
  String get clearRecentSearches => 'Xóa các tìm kiếm gần đây';

  @override
  String get searchBackClears => 'Nút Quay lại: xóa tìm kiếm';

  @override
  String get letterGridSpace => 'Dấu cách';

  @override
  String get letterGridBackspace => 'Xóa lùi';

  @override
  String get letterGridKeyboard => 'Bàn phím hệ thống';

  @override
  String get exploreFilters => 'Bộ lọc';

  @override
  String exploreFiltersActive(int count) {
    return 'Bộ lọc, đang bật $count';
  }

  @override
  String get exploreGenre => 'Thể loại';

  @override
  String get exploreYear => 'Năm';

  @override
  String get exploreRating => 'Đánh giá';

  @override
  String get exploreTitleLanguage => 'Ngôn ngữ tiêu đề';

  @override
  String get exploreAnyGenre => 'Mọi thể loại';

  @override
  String get exploreAnyYear => 'Mọi năm';

  @override
  String get exploreAnyRating => 'Mọi mức đánh giá';

  @override
  String exploreRatingAtLeast(int rating) {
    return 'Từ $rating sao';
  }

  @override
  String exploreLanguageChip(String language) {
    return 'Ngôn ngữ: $language';
  }

  @override
  String exploreTitleLanguageChip(String language) {
    return 'Tiêu đề: $language';
  }

  @override
  String get exploreClear => 'Xóa bộ lọc';

  @override
  String get exploreDone => 'Xong';

  @override
  String get exploreRemoveFilter => 'Xóa bộ lọc này';

  @override
  String get exploreTitleRomaji => 'Romaji';

  @override
  String get exploreTitleNative => 'Nguyên bản';

  @override
  String get exploreTrendingTvShows => 'Chương trình TV thịnh hành';

  @override
  String get exploreAiringToday => 'Phát sóng hôm nay';

  @override
  String get exploreAnimeTrending => 'Đang thịnh hành';

  @override
  String get exploreAnimeAiredRecently => 'Mới khởi chiếu';

  @override
  String get exploreAnimeTopSeason => 'Hay nhất mùa này';

  @override
  String get exploreAnimeBestLastSeason => 'Hay nhất mùa trước';

  @override
  String get exploreNeedsTmdbKey => 'Trang Khám phá cần mã API TMDB';

  @override
  String get exploreNeedsTmdbKeyHint =>
      'Phim điện ảnh và phim bộ đến từ TMDB. Anime và Stremio không cần mã API.';

  @override
  String get exploreRowFailed => 'Không thể tải mục này';

  @override
  String get exploreLoadFailed => 'Không thể tải Khám phá';

  @override
  String exploreRated(String score) {
    return '★ $score';
  }

  @override
  String get titleTmdbUnreachable =>
      'Không thể kết nối với TMDB nên không thể tìm nguồn';

  @override
  String get sourcesCached => 'Có sẵn';

  @override
  String get sourcesOpensApp => 'Ứng dụng khác';

  @override
  String get libraryHistory => 'Lịch sử';

  @override
  String get libraryNoDownloadsHint =>
      'Phim và tập phim bạn tải xuống sẽ phát ở đây, kể cả khi ngoại tuyến.';

  @override
  String get libraryNoBookmarks => 'Chưa lưu nội dung nào';

  @override
  String get libraryNoBookmarksHint =>
      'Lưu một nội dung từ trang chi tiết để nội dung đó hiện ở đây.';

  @override
  String get libraryNoHistory => 'Chưa có gì ở đây';

  @override
  String get libraryNoHistoryHint => 'Nội dung bạn xem sẽ hiện ở đây.';

  @override
  String get libraryDownloadsFailed => 'Không thể tải danh sách tải xuống';

  @override
  String get libraryBookmarksFailed => 'Không thể tải mục Đã lưu';

  @override
  String get libraryHistoryFailed => 'Không thể tải lịch sử';

  @override
  String get bookmark => 'Lưu';

  @override
  String get settingsFullScreenLine =>
      'Ứng dụng chiếm toàn màn hình và trình phát dùng bố cục TV, dành cho máy tính nối với TV.';

  @override
  String get settingsGeneralLine => 'Ngôn ngữ, tab khởi động, lịch sử xem';

  @override
  String get settingsSystemDefault => 'Mặc định của hệ thống';

  @override
  String get settingsWatchHistoryOn => 'Dùng cho Tiếp tục xem';

  @override
  String get searchChipSiteCheck => 'chờ xác minh';

  @override
  String searchChipLabelSiteCheck(String provider) {
    return '$provider, đang chờ trang web xác minh';
  }

  @override
  String get searchCheckStateChecking => 'Đang tự động xác minh…';

  @override
  String get searchCheckStateOpening => 'Đang mở trang xác minh…';

  @override
  String get sourcesOpen => 'Mở';

  @override
  String get sourcesPeerToPeer => 'P2P';

  @override
  String extensionFailedBlocked(String host) {
    return '$host đã chặn kết nối này; hãy thử khi không dùng VPN';
  }

  @override
  String extensionFailedHttp(String host, String status) {
    return '$host trả về lỗi $status';
  }

  @override
  String get extensionNotHandled => 'Không hỗ trợ loại nội dung này';

  @override
  String sourcesOfSystem(String system) {
    return 'Nguồn $system';
  }

  @override
  String get sourcesAsking => 'Đang tìm trong các add-on…';

  @override
  String get sourcesSearchingLinks => 'Đang tìm nguồn…';

  @override
  String sourcesFromAddons(int links, int addons) {
    String _temp0 = intl.Intl.pluralLogic(
      links,
      locale: localeName,
      other: '$links nguồn',
    );
    String _temp1 = intl.Intl.pluralLogic(
      addons,
      locale: localeName,
      other: '$addons add-on',
    );
    return '$_temp0 từ $_temp1';
  }

  @override
  String sourcesFound(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Đã tìm thấy $count nguồn',
    );
    return '$_temp0';
  }

  @override
  String sourcesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count nguồn',
    );
    return '$_temp0';
  }

  @override
  String sourcesCountUnavailable(int count, int unavailable) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count nguồn',
    );
    return '$_temp0, $unavailable không dùng được';
  }

  @override
  String sourcesWorking(int count) {
    return '$count dùng được';
  }

  @override
  String sourcesWorkingUnavailable(int working, int unavailable) {
    return '$working dùng được, $unavailable không dùng được';
  }

  @override
  String sourcesUnavailable(int count) {
    return '$count không dùng được';
  }

  @override
  String get sourcesTopPick => 'Lựa chọn hàng đầu';

  @override
  String sourcesReady(int count) {
    return 'Sẵn sàng phát ($count)';
  }

  @override
  String get sourcesTested => 'Đã kiểm tra';

  @override
  String get sourcesDirect => 'Direct';

  @override
  String get sourcesNoneForTitle => 'Không có nguồn cho nội dung này';

  @override
  String get sourcesWaiting => 'Đang chờ…';

  @override
  String sourcesBlocked(int status) {
    return 'Bị chặn ($status)';
  }

  @override
  String sourcesNotFound(int status) {
    return 'Không tìm thấy ($status)';
  }

  @override
  String get sourcesUnreachable => 'Không kết nối được';

  @override
  String get sourcesTimedOut => 'Hết thời gian chờ';

  @override
  String get sourcesClearFilters => 'Xóa bộ lọc';

  @override
  String get sourcesEmptyNoneOn =>
      'Chưa bật add-on hay scraper nào có thể tìm nguồn. Hãy thêm trong Tiện ích mở rộng.';

  @override
  String get sourcesEmptyNoId =>
      'Nội dung này không có ID TMDB hay IMDb nên không thể tìm nguồn';

  @override
  String get sourcesEmptyNotHandledAddons =>
      'Không add-on nào của bạn có nguồn cho loại nội dung này.';

  @override
  String get sourcesEmptyNotHandledScrapers =>
      'Không scraper nào của bạn có nguồn cho loại nội dung này.';

  @override
  String get sourcesEmptyNotHandledBoth =>
      'Không add-on hay scraper nào của bạn có nguồn cho loại nội dung này.';

  @override
  String get sourcesEmptyNothingFoundAddons =>
      'Không add-on nào trả về nguồn cho nội dung này.';

  @override
  String get sourcesEmptyNothingFoundBoth =>
      'Không add-on hay scraper nào trả về nguồn cho nội dung này.';

  @override
  String get sourcesEmptyAllFailedAddons =>
      'Tất cả add-on đều thất bại. Kiểm tra kết nối hoặc cập nhật add-on.';

  @override
  String get sourcesEmptyAllFailedBoth =>
      'Tất cả add-on và scraper đều thất bại. Kiểm tra kết nối hoặc cập nhật tiện ích.';

  @override
  String sourcesEmptySomeFailedAddons(int failed, int total) {
    return 'Không tìm thấy nguồn nào. $failed/$total add-on thất bại.';
  }

  @override
  String sourcesEmptySomeFailedBoth(int failed, int total) {
    return 'Không tìm thấy nguồn nào. $failed/$total add-on và scraper thất bại.';
  }

  @override
  String get bookmarkRemoved => 'Đã xóa khỏi Đã lưu';

  @override
  String get libraryUndo => 'Hoàn tác';

  @override
  String get libraryCantOpen => 'Không thể mở nội dung này từ đây.';

  @override
  String get libraryRemoveFailed => 'Không thể xóa. Hãy thử lại.';

  @override
  String get libraryStillLoading =>
      'Tiện ích vẫn đang được tải. Hãy thử lại sau giây lát.';

  @override
  String get historyTitle => 'Lịch sử xem';

  @override
  String get historyOff =>
      'Lịch sử xem đang tắt nên không có gì mới được thêm vào.';

  @override
  String get libraryDownloadQueue => 'Hàng đợi tải xuống';

  @override
  String get libraryInProgress => 'Chưa hoàn tất';

  @override
  String libraryCountDownloading(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString đang tải xuống';
  }

  @override
  String libraryCountQueued(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString trong hàng đợi';
  }

  @override
  String libraryCountWaiting(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString đang chờ';
  }

  @override
  String libraryCountPaused(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString đã tạm dừng';
  }

  @override
  String libraryCountFailed(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString thất bại';
  }

  @override
  String libraryCountDone(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString đã xong';
  }

  @override
  String get libraryStatusQueued => 'Trong hàng đợi';

  @override
  String get libraryStatusStarting => 'Đang bắt đầu';

  @override
  String get libraryStatusWaiting => 'Đang chờ';

  @override
  String get libraryReasonNoSpace => 'Không đủ dung lượng';

  @override
  String get libraryReasonConnection => 'Đã mất kết nối';

  @override
  String get libraryReasonNoAccess => 'Không có quyền truy cập thư mục';

  @override
  String get libraryReasonLink => 'Liên kết không còn hoạt động';

  @override
  String get libraryReasonNoLink => 'Không tìm thấy nguồn nào';

  @override
  String get libraryFindsLink => 'Đang tìm liên kết mới';

  @override
  String get libraryReasonUnsupported => 'Không thể tải xuống loại này';

  @override
  String get libraryFileGone =>
      'Không tìm thấy tệp. Tệp đã bị di chuyển hoặc bị xóa.';

  @override
  String get libraryFileOutOfReach =>
      'Không thể truy cập thư mục. Thẻ nhớ hoặc ổ đĩa đã được kết nối chưa?';

  @override
  String libraryEpisodeNamed(String number, String name) {
    return '$number: $name';
  }

  @override
  String get libraryShowEpisodes => 'Hiện các tập';

  @override
  String get libraryHideEpisodes => 'Ẩn các tập';

  @override
  String libraryArrived(String received, String total) {
    return '$received / $total';
  }

  @override
  String libraryArrivedAbout(String received, String total) {
    return '$received / khoảng $total';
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
    return 'Khoảng $size';
  }

  @override
  String get settingsGroupPreferences => 'Tùy chọn';

  @override
  String get settingsGroupApp => 'Ứng dụng';

  @override
  String get settingsSkystreamLine => 'Kho lưu trữ và tiện ích trong đó';

  @override
  String get settingsNuvioLine => 'Scraper dùng để tìm nguồn';

  @override
  String get settingsStremioLine => 'Danh mục, nguồn và phụ đề';

  @override
  String get settingsAppLine => 'Tùy chọn nhà phát triển';

  @override
  String get settingsAboutLine => 'Nhà phát triển, cộng đồng, phiên bản';

  @override
  String get settingsNotSaved =>
      'Không thể lưu thay đổi này. Thay đổi chỉ có hiệu lực đến khi bạn đóng ứng dụng.';

  @override
  String get settingsSkystream => 'Nhà cung cấp SkyStream';

  @override
  String get settingsApp => 'Dữ liệu & phát triển';

  @override
  String sourceNumber(int number) {
    return 'Nguồn $number';
  }

  @override
  String get librarySelect => 'Chọn';

  @override
  String librarySelectedCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Đã chọn $countString';
  }

  @override
  String librarySelectedOf(int selected, int count) {
    final intl.NumberFormat selectedNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String selectedString = selectedNumberFormat.format(selected);
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Đã chọn $selectedString trên $countString';
  }

  @override
  String get librarySelectAll => 'Chọn tất cả';

  @override
  String get libraryDeselectAll => 'Bỏ chọn tất cả';

  @override
  String get libraryCancelSelection => 'Hủy chọn';

  @override
  String get librarySelectDone => 'Xong';

  @override
  String get libraryDeleteSelected => 'Xóa mục đã chọn';

  @override
  String libraryDeleteCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Xóa $countString';
  }

  @override
  String get libraryDeleteOne => 'Xóa mục tải xuống này?';

  @override
  String libraryDeleteEpisodes(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Xóa $countString tập?',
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
      other: 'Xóa $countString mục tải xuống?',
    );
    return '$_temp0';
  }

  @override
  String libraryDeleteOneBody(String name) {
    return '“$name” sẽ bị xóa khỏi thiết bị này.';
  }

  @override
  String libraryDeleteManyBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Các mục này sẽ bị xóa khỏi thiết bị này.',
      one: 'Mục này sẽ bị xóa khỏi thiết bị này.',
    );
    return '$_temp0';
  }

  @override
  String libraryDeleteFrees(String size) {
    return 'Thao tác này giải phóng $size.';
  }

  @override
  String libraryDeletePartBody(String name) {
    return 'Dữ liệu đã tải xuống của “$name” sẽ bị xóa.';
  }

  @override
  String libraryDeletePartsBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Dữ liệu đã tải xuống của các mục này sẽ bị xóa.',
      one: 'Dữ liệu đã tải xuống của mục này sẽ bị xóa.',
    );
    return '$_temp0';
  }

  @override
  String get libraryRemoveQuestion => 'Xóa khỏi danh sách?';

  @override
  String libraryRemoveGone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Tệp không còn ở đó nữa.',
    );
    return '$_temp0';
  }

  @override
  String libraryRemoveOutOfReach(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Hiện không thể truy cập tệp nên tệp vẫn ở nguyên chỗ cũ.',
    );
    return '$_temp0';
  }

  @override
  String libraryRefusedOne(String name) {
    return 'Không thể xóa “$name”';
  }

  @override
  String libraryRefusedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Không thể xóa $count mục tải xuống',
    );
    return '$_temp0';
  }

  @override
  String libraryRefusedBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Tệp vẫn ở nguyên chỗ cũ. Chỉ xóa khỏi danh sách?',
    );
    return '$_temp0';
  }

  @override
  String get libraryKeep => 'Giữ lại';

  @override
  String libraryStayOutOfReach(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count mục tải xuống vẫn ở trong danh sách. Hiện không thể truy cập thư mục.',
    );
    return '$_temp0';
  }

  @override
  String libraryStayRefused(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Không thể xóa $count mục tải xuống, nên vẫn giữ trong danh sách.',
    );
    return '$_temp0';
  }

  @override
  String get libraryRemoveLater =>
      'Chưa thể xóa mục đó. Hãy thử lại sau giây lát.';

  @override
  String get libraryDeleted => 'Đã xóa';

  @override
  String get libraryCancelDownload => 'Ngừng tải xuống';

  @override
  String get libraryCancelQuestion => 'Ngừng tải xuống nội dung này?';

  @override
  String libraryCancelBody(String size) {
    return '$size đã tải xuống sẽ bị xóa.';
  }

  @override
  String get libraryDownloadFailed => 'Tải xuống thất bại';

  @override
  String libraryStartFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Không thể bắt đầu $count mục tải xuống. Hãy thử lại.',
      one: 'Không thể bắt đầu tải xuống. Hãy thử lại.',
    );
    return '$_temp0';
  }

  @override
  String get libraryQueuedHint =>
      'Sẽ bắt đầu khi một mục tải xuống khác hoàn tất.';

  @override
  String get libraryWaits => 'Sẽ tự động tiếp tục.';

  @override
  String get libraryWaitsNetwork => 'Không có kết nối. Sẽ tự động tiếp tục.';

  @override
  String get libraryWaitsBusy => 'Trang web đang bận. Sẽ tự động tiếp tục.';

  @override
  String get libraryOnlyWhileOpen => 'Chỉ tải xuống khi SkyStream đang mở.';

  @override
  String get libraryReasonTooLarge =>
      'Ổ đĩa này không chứa được tệp lớn hơn 4 GB';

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
    return '$hours giờ $minutes phút';
  }

  @override
  String libraryTimeMinutes(String minutes) {
    return '$minutes phút';
  }

  @override
  String get libraryTimeSoon => 'chưa đầy 1 phút';

  @override
  String get libraryPauseAll => 'Tạm dừng tất cả';

  @override
  String get libraryResumeAll => 'Tiếp tục tất cả';

  @override
  String get libraryDownloadAgain => 'Tải xuống lại';

  @override
  String get libraryWaitingNetwork => 'Không có kết nối';

  @override
  String get libraryWaitingBusy => 'Trang web đang bận';

  @override
  String libraryTimeLeft(String time) {
    return 'Còn $time';
  }

  @override
  String get playerReasonUnsupported =>
      'thiết bị này không phát được loại nguồn này';

  @override
  String get homePreviousSlide => 'Mục trước';

  @override
  String get homeNextSlide => 'Mục tiếp theo';

  @override
  String get bookmarkAdded => 'Đã thêm vào Đã lưu';

  @override
  String syncedRemoved(String title) {
    return 'Đã xóa “$title” khỏi Trakt';
  }

  @override
  String get exploreSource => 'Nội dung Khám phá';

  @override
  String get exploreSourceMovies => 'Phim & chương trình';

  @override
  String get exploreSourceMoviesFrom => 'Phim điện ảnh và phim bộ từ TMDB';

  @override
  String get exploreSourceAnimeFrom => 'Anime từ AniList';

  @override
  String exploreSourceNamed(String source) {
    return 'Nội dung Khám phá: $source';
  }

  @override
  String get exploreFilterOn => 'đang bật bộ lọc';

  @override
  String get searchProvidersNone => 'Không có nhà cung cấp nào khớp';

  @override
  String get homeRefresh => 'Làm mới';

  @override
  String get exploreHeroFailed => 'Không thể tải các nội dung này';

  @override
  String get exploreNothingMatches => 'Không có gì khớp với các bộ lọc này';

  @override
  String get exploreNothingHere => 'Hiện chưa có gì ở đây';

  @override
  String get settingsGroupAccounts => 'Tài khoản & mạng';

  @override
  String get settingsLinkElsewhere =>
      'Mở địa chỉ này trên điện thoại hoặc máy tính';

  @override
  String get settingsLinkNotOpened => 'Không thể mở địa chỉ này';

  @override
  String libraryEpisodeVoice(String episode, String voice) {
    return '$episode ($voice)';
  }

  @override
  String titleEpisodeNumber(int number) {
    return 'Tập $number';
  }

  @override
  String get titleEpisodeNoName => 'Tập phim';

  @override
  String titleEpisodesInRange(String range) {
    return 'Tập $range';
  }

  @override
  String titleSpokenRating(String score) {
    return 'Điểm đánh giá $score';
  }

  @override
  String titleSpokenMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count phút',
    );
    return '$_temp0';
  }

  @override
  String titleSpokenMinutesLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Còn $count phút',
    );
    return '$_temp0';
  }

  @override
  String titlePlayerNotInstalled(String player) {
    return '$player chưa được cài đặt nên trình phát tích hợp đã phát nội dung này.';
  }

  @override
  String titlePlayerFailed(String player) {
    return '$player không mở được nội dung này nên trình phát tích hợp đã phát thay.';
  }

  @override
  String titlePlayerMayFail(String player) {
    return '$player có thể không phát được nội dung này.';
  }

  @override
  String get sourcesRefresh => 'Làm mới';

  @override
  String get sourcesDetails => 'Chi tiết';

  @override
  String get sourcesDetailsHide => 'Ẩn';

  @override
  String sourcesStatusAddons(int count) {
    return 'Trạng thái add-on · $count';
  }

  @override
  String sourcesStatusScrapers(int count) {
    return 'Scraper Nuvio · $count';
  }

  @override
  String sourcesStatusBoth(int count) {
    return 'Add-on và scraper · $count';
  }

  @override
  String sourcesTriedIds(String ids) {
    return 'ID đã thử: $ids';
  }

  @override
  String get sourcesCopy => 'Sao chép';

  @override
  String get sourcesCopied => 'Đã sao chép thông tin chẩn đoán';

  @override
  String get sourcesWhy => 'Vì sao?';

  @override
  String get sourcesNoLink => 'Nguồn này không có liên kết nào dùng được.';

  @override
  String sourcesOpenFailed(String name) {
    return 'Không thể mở $name.';
  }

  @override
  String get seasonSpecials => 'Tập đặc biệt';

  @override
  String get libraryNoticeRunning => 'Đang tải xuống';

  @override
  String get libraryNoticeFinished => 'Đã tải xuống';

  @override
  String get libraryNoticeStopped => 'Đã dừng. Mở SkyStream để tiếp tục.';

  @override
  String playerNameAndState(String name, String state) {
    return '$name: $state';
  }

  @override
  String get watchParty => 'Buổi xem chung';

  @override
  String get partyStart => 'Bắt đầu buổi xem chung';

  @override
  String get partyAbout =>
      'Mỗi người phát từ tiện ích của riêng mình. Mọi người xem cùng một lúc, cùng tạm dừng và cùng trò chuyện.';

  @override
  String get partyCode => 'Mã tham gia';

  @override
  String get partyShare => 'Chia sẻ';

  @override
  String partyInvitation(String title, String code) {
    return 'Cùng xem “$title” với mình trên SkyStream nhé. Mở Cài đặt, chọn “Tham gia bằng mã” rồi nhập $code.';
  }

  @override
  String get partyHere => 'Đang có mặt';

  @override
  String get partyInvite => 'Mời';

  @override
  String get partyChat => 'Trò chuyện';

  @override
  String partyYou(String name) {
    return '$name (bạn)';
  }

  @override
  String get partyGuest => 'Khách';

  @override
  String get partyHost => 'Người tổ chức';

  @override
  String get partyReady => 'Sẵn sàng';

  @override
  String get partyLooking => 'Đang tìm nguồn';

  @override
  String get partyNoSource => 'Không tìm thấy nguồn';

  @override
  String get partyAway => 'Tạm vắng';

  @override
  String get partyTogether => 'Cùng bắt đầu';

  @override
  String get partyHostStarts => 'Người tổ chức sẽ bắt đầu phim.';

  @override
  String get partyComeBack => 'Quay lại phim';

  @override
  String get partyMissing =>
      'Không tiện ích nào của bạn có phim này. Hãy tự chọn một nguồn, phim sẽ phát cùng lúc với mọi người.';

  @override
  String get partyByHand =>
      'Hãy chọn một nguồn, phim sẽ phát cùng lúc với mọi người.';

  @override
  String get partyEveryone => 'Mọi người đều có thể tạm dừng';

  @override
  String get partyLeave => 'Rời buổi xem chung';

  @override
  String get partyName => 'Tên của bạn';

  @override
  String get partyJoin => 'Tham gia bằng mã';

  @override
  String get partyJoinLine => 'Xem cùng người đã bắt đầu một buổi xem chung';

  @override
  String get partyJoinNow => 'Tham gia';

  @override
  String get partyCodeWrong => 'Mã gồm 8 ký tự, có cả chữ cái và chữ số.';

  @override
  String get partyConnecting => 'Đang kết nối…';

  @override
  String get partyAgain => 'Đang kết nối lại…';

  @override
  String get partyNotThere =>
      'Không có buổi xem chung nào dùng mã này. Có thể buổi đó đã kết thúc.';

  @override
  String get partyFull => 'Buổi xem chung này đã đủ người.';

  @override
  String get partyTooMany => 'Bạn đã thử quá nhiều lần. Hãy thử lại sau 1 giờ.';

  @override
  String get partyClosed =>
      'Buổi xem chung hiện không khả dụng. Hãy thử lại sau.';

  @override
  String get partyOffline =>
      'Không thể kết nối với buổi xem chung. Hãy kiểm tra kết nối.';

  @override
  String get partyOver => 'Buổi xem chung đã kết thúc.';

  @override
  String get partyMessage => 'Tin nhắn';

  @override
  String get partySend => 'Gửi';

  @override
  String get partyNoMessages => 'Chưa có tin nhắn nào';

  @override
  String partyPaused(String name) {
    return '$name đã tạm dừng cho mọi người';
  }

  @override
  String get partyYouPaused => 'Bạn đã tạm dừng cho mọi người';

  @override
  String partyWaitingFor(String name) {
    return 'Đang chờ $name';
  }

  @override
  String partyWaitingForMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Đang chờ $count người',
    );
    return '$_temp0';
  }

  @override
  String partyPeople(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count người đang có mặt',
    );
    return '$_temp0';
  }

  @override
  String get partyOnlyHostPauses => 'Chỉ người tổ chức mới có thể tạm dừng';

  @override
  String get partyOnlyHostJumps => 'Chỉ người tổ chức mới có thể tua';

  @override
  String get partyOnlyHostPicks =>
      'Chỉ người tổ chức mới có thể chọn nội dung phát';

  @override
  String get partyGoesOn => 'Bạn vẫn đang trong buổi xem chung.';

  @override
  String partySwitch(String title) {
    return 'Chuyển sang “$title”';
  }

  @override
  String get partyNoSwitch => 'Hiện không thể chọn phim khác.';

  @override
  String playerOptionsSubtitles(String track) {
    return 'Tùy chọn, phụ đề: $track';
  }

  @override
  String get playerSeekBar => 'Thanh tiến trình';

  @override
  String playerSpokenHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count giờ',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count phút',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count giây',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenPlace(String time, String length) {
    return '$time trên tổng $length';
  }

  @override
  String get playerShowControls => 'Hiện nút điều khiển';

  @override
  String get playerNextEpisode => 'Tập tiếp theo';

  @override
  String playerNextEpisodeIn(int count) {
    return 'Tập tiếp sau $count giây';
  }

  @override
  String playerNextStartsAfter(int count) {
    return 'Tự động phát sau $count giây';
  }

  @override
  String playerNextSkips(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Sẽ bỏ qua $count tập filler',
    );
    return '$_temp0';
  }

  @override
  String get settingsNotSavedUndone => 'Không thể lưu thay đổi này.';

  @override
  String get settingsPlayerLine => 'Cử chỉ, phát video, chất lượng, nút';

  @override
  String get settingsPlayerGestures => 'Cử chỉ chạm';

  @override
  String get settingsPlayerPlayback => 'Phát video';

  @override
  String get settingsPlayerControls => 'Nút điều khiển';

  @override
  String get settingsMaximumVolume => 'Âm lượng tối đa';

  @override
  String settingsVolumeLouder(int percent) {
    return '$percent% · to hơn bản gốc';
  }

  @override
  String settingsVolumeNoBoost(int percent) {
    return '$percent% · không tăng âm';
  }

  @override
  String get settingsMaximumVolumeHelp =>
      'Trên 100%, trình phát làm âm thanh to hơn bản gốc. Phim nhỏ tiếng sẽ to hơn, phim to tiếng có thể bị méo tiếng.';

  @override
  String get settingsQualityFilter => 'Chế độ lọc chất lượng';

  @override
  String get settingsQualityFilterAll => 'Hiện tất cả (chỉ sắp xếp)';

  @override
  String get settingsQualityFilterAllLine =>
      'Các nguồn được sắp xếp theo chất lượng ưu tiên của bạn nhưng không nguồn nào bị ẩn.';

  @override
  String get settingsQualityFilterHideBelow => 'Ẩn nguồn dưới mức ưu tiên';

  @override
  String get settingsQualityFilterHideBelowLine =>
      'Chỉ hiện nguồn có chất lượng bằng hoặc cao hơn mức ưu tiên của bạn. Nếu không có nguồn nào phù hợp, tất cả nguồn sẽ được hiện.';

  @override
  String get settingsQualityFilterHideAbove => 'Ẩn nguồn trên mức ưu tiên';

  @override
  String get settingsQualityFilterHideAboveLine =>
      'Chỉ hiện nguồn có chất lượng bằng hoặc thấp hơn mức ưu tiên của bạn (chế độ tiết kiệm dữ liệu). Nếu không có nguồn nào phù hợp, tất cả nguồn sẽ được hiện.';

  @override
  String get settingsQualityFilterNote =>
      'Ưu tiên chất lượng (Wi-Fi / di động) quyết định mức được dùng làm ngưỡng cho bộ lọc này.';

  @override
  String get settingsSubtitlesLine => 'Mặc định, cỡ chữ, màu, vị trí';

  @override
  String get settingsSubtitlesAppearance => 'Kiểu hiển thị';

  @override
  String get settingsSubtitlesPreview => 'Xem trước phụ đề';

  @override
  String get settingsNetworkLine => 'DNS qua HTTPS, Proxy GitHub';

  @override
  String get settingsDnsLine =>
      'Tra địa chỉ trang web qua kết nối được mã hóa, trong toàn bộ ứng dụng và các tiện ích.';

  @override
  String settingsDnsSilent(String service) {
    return '$service · không phản hồi nên đang dùng DNS của thiết bị';
  }

  @override
  String get settingsDnsAddressNeeded => 'Nhập địa chỉ bắt đầu bằng https://';

  @override
  String settingsDnsNoAnswer(String host) {
    return '$host không phản hồi.';
  }

  @override
  String settingsDnsNotDns(String host) {
    return '$host có phản hồi, nhưng không phải là máy chủ DNS qua HTTPS.';
  }

  @override
  String settingsDnsRefused(String host) {
    return '$host từ chối phản hồi ứng dụng này.';
  }

  @override
  String settingsDnsBlocksAds(String host) {
    return '$host · chặn quảng cáo';
  }

  @override
  String get settingsSaveAnyway => 'Vẫn lưu';

  @override
  String get libraryFolder => 'Vị trí tải xuống';

  @override
  String get libraryFolderUsual => 'Thư mục Tải xuống của thiết bị này';

  @override
  String get libraryFolderOther => 'Thư mục khác';

  @override
  String get libraryFolderOtherHint => 'Trên thẻ nhớ, ổ đĩa hoặc nơi khác';

  @override
  String get libraryFolderNote =>
      'Video được lưu vào một thư mục tên là Skystream ở đó. Nội dung bạn đã tải xuống vẫn ở nguyên chỗ cũ.';

  @override
  String get libraryFolderTrying =>
      'Đang kiểm tra xem ứng dụng có lưu được ở đó không…';

  @override
  String get libraryFolderFull => 'Thư mục đó không còn dung lượng trống.';

  @override
  String get libraryFolderNotAllowed =>
      'Ứng dụng không được phép lưu ở đó. Bạn có thể thay đổi điều này trong phần cài đặt của thiết bị.';

  @override
  String get libraryFolderUnwritable =>
      'Ứng dụng không thể lưu vào thư mục đó. Vui lòng chọn thư mục khác.';

  @override
  String get libraryFolderGone =>
      'Không thể truy cập thư mục đó. Ổ đĩa hoặc thẻ nhớ có còn được kết nối không?';

  @override
  String get libraryFolderNoWindow => 'Thiết bị này không hỗ trợ chọn thư mục.';

  @override
  String get libraryParallel => 'Tải xuống song song';

  @override
  String libraryParallelCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count mục cùng lúc',
      one: 'Từng mục một',
    );
    return '$_temp0';
  }

  @override
  String get libraryConnections => 'Số kết nối cho mỗi mục tải xuống';

  @override
  String libraryConnectionsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count kết nối',
    );
    return '$_temp0';
  }

  @override
  String get libraryConnectionsNote =>
      'Dùng nhiều kết nối có thể nhanh hơn. Một số trang web chỉ cho phép một kết nối.';

  @override
  String get searchMoviesAndShows => 'Phim & chương trình';

  @override
  String searchIn(String what) {
    return 'Tìm trong: $what';
  }

  @override
  String searchStatusProviders(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count nhà cung cấp',
    );
    return '$_temp0';
  }

  @override
  String searchStatusAnswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count đã phản hồi',
    );
    return '$_temp0';
  }

  @override
  String searchStatusAllAnswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'tất cả đã phản hồi',
      one: 'đã phản hồi',
    );
    return '$_temp0';
  }

  @override
  String searchStatusFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count lỗi',
    );
    return '$_temp0';
  }

  @override
  String searchStatusSiteChecks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count chờ xác minh',
    );
    return '$_temp0';
  }

  @override
  String get searchOneSearching => 'Đang tìm kiếm…';

  @override
  String get searchOneSiteCheck => 'Đang chờ trang web xác minh';

  @override
  String searchOneSoFar(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count kết quả',
    );
    return '$_temp0 đến lúc này';
  }

  @override
  String get gridAddonGone => 'Add-on này đang tắt hoặc không còn được cài đặt';

  @override
  String get gridManageAddons => 'Quản lý add-on';

  @override
  String get exploreSourceStremioFrom => 'Danh mục từ các add-on của bạn';

  @override
  String get exploreStremio => 'Khám phá Stremio';

  @override
  String exploreAddonCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count add-on',
    );
    return '$_temp0';
  }

  @override
  String exploreCatalogCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count danh mục',
    );
    return '$_temp0';
  }

  @override
  String get exploreNoStreams =>
      'Chưa add-on nào của bạn có nguồn. Hãy cài đặt một add-on có nguồn để phát.';

  @override
  String get exploreNoAddons => 'Chưa có add-on nào';

  @override
  String get exploreNoAddonsHint =>
      'Cài đặt Cinemeta để có danh mục, rồi cài đặt một add-on có nguồn.';

  @override
  String get exploreNoCatalogs => 'Không có danh mục nào để duyệt';

  @override
  String get exploreNoCatalogsHint =>
      'Không add-on nào của bạn có danh mục. Cinemeta thì có.';

  @override
  String get exploreCatalogsEmpty => 'Danh mục của bạn hiện đang trống';

  @override
  String get exploreSearchNone => 'Không tìm thấy kết quả';

  @override
  String get exploreSearchNoneHint =>
      'Hãy thử tên khác hoặc kiểm tra chính tả.';

  @override
  String homeCheckRunning(String site) {
    return 'Đang tự động xác minh với $site…';
  }

  @override
  String get playerPlaysFromStartOnly =>
      'Nguồn này không tua được, chỉ phát từ đầu.';

  @override
  String get playerMinuteMissing =>
      'Video này bị thiếu khoảng 1 phút nội dung.';

  @override
  String get playerSubtitlesNotLoaded => 'Không thể tải phụ đề này.';

  @override
  String get playerAudioNotPlayable => 'Không thể phát kênh âm thanh đó.';

  @override
  String get playerReasonUndecodable =>
      'thiết bị này không phát được định dạng video này';

  @override
  String get settingsDefaultPlayerNote =>
      'Trình phát khác phải được cài đặt sẵn. Nội dung bạn xem ở đó không được thêm vào lịch sử.';

  @override
  String get settingsLinkQrCode => 'Mã QR của địa chỉ này';

  @override
  String get accountSubtitleServices => 'Dịch vụ phụ đề';

  @override
  String get accountBuiltIn => 'Dùng được ngay, không cần tài khoản';

  @override
  String get accountOwnKey => 'Mã API của riêng bạn';

  @override
  String get accountKeySaved => 'Đã lưu mã API';

  @override
  String get accountNotSet => 'Chưa thiết lập';

  @override
  String accountSignedInAs(String name) {
    return 'Đã đăng nhập với tên $name';
  }

  @override
  String accountSetUp(String service) {
    return '$service đã được thiết lập.';
  }

  @override
  String get accountKeyOptional => 'Mã API (không bắt buộc)';

  @override
  String get accountKeyNeeded => 'Nhập mã API của bạn.';

  @override
  String get accountBothOrNeither =>
      'Nhập cả tên và mật khẩu, hoặc để trống cả hai.';

  @override
  String get accountShowPassword => 'Hiện mật khẩu';

  @override
  String get accountCreate => 'Tạo tài khoản';

  @override
  String get accountGetKey => 'Lấy mã API';

  @override
  String get accountSubDlFetch =>
      'Hoặc đăng nhập để tự động lấy mã API. Mật khẩu của bạn không được lưu lại.';

  @override
  String accountKeyUnknown(String service) {
    return '$service không nhận ra mã API này. Hãy sao chép lại từ tài khoản của bạn.';
  }

  @override
  String accountSignInRefused(String service) {
    return '$service không chấp nhận tên hoặc mật khẩu này.';
  }

  @override
  String accountWithoutKey(String service) {
    return 'Tài khoản $service này chưa có mã API. Hãy tạo mã trên trang web của dịch vụ.';
  }

  @override
  String accountNoAnswer(String service) {
    return 'Không thể kết nối với $service. Hãy kiểm tra kết nối.';
  }

  @override
  String accountPause(String service) {
    return '$service yêu cầu chờ một lúc. Hãy thử lại sau.';
  }

  @override
  String accountPauseMinutes(String service, int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: '$service yêu cầu chờ một lúc. Hãy thử lại sau $minutes phút.',
    );
    return '$_temp0';
  }

  @override
  String accountBlocked(String service) {
    return '$service trả về một trang web thay vì dữ liệu. Mạng của bạn hoặc một bước xác minh bot có thể đang chặn. Hãy thử mạng khác.';
  }

  @override
  String accountBlockedTryDns(String service) {
    return '$service trả về một trang web thay vì dữ liệu. Mạng của bạn hoặc một bước xác minh bot có thể đang chặn. Hãy thử mạng khác, hoặc bật DNS qua HTTPS trong Cài đặt › Mạng.';
  }

  @override
  String accountUnreadable(String service) {
    return 'SkyStream không hiểu phản hồi của $service.';
  }

  @override
  String get accountUnprotected =>
      'Bộ nhớ bảo mật của máy tính này không nhận thông tin đăng nhập của SkyStream. Thông tin đó được giữ trong tệp cài đặt của ứng dụng, nơi các chương trình khác có thể đọc được.';

  @override
  String get settingsIntegrations => 'Tích hợp & siêu dữ liệu';

  @override
  String get settingsIntegrationsLine => 'Mã API TMDB, nút bỏ qua';

  @override
  String get settingsMetadata => 'Siêu dữ liệu';

  @override
  String get settingsSkipping => 'Nút bỏ qua';

  @override
  String get settingsAnimeSkip => 'AnimeSkip';

  @override
  String get settingsAnimeSkipLine =>
      'Tìm phần giới thiệu và phần kết thúc của anime · Beta';

  @override
  String get settingsIntroDb => 'IntroDB';

  @override
  String get settingsIntroDbLine => 'Tìm phần giới thiệu của phim bộ · Beta';

  @override
  String get accountTmdbKey => 'Mã API TMDB';

  @override
  String get accountTmdbNuvio => 'Đang dùng mã API của Nuvio';

  @override
  String get accountTmdbMissing =>
      'Chưa thiết lập. Trang Khám phá và áp phích cần mã này.';

  @override
  String get accountTmdbHelp =>
      'Phim điện ảnh và phim bộ trong Khám phá, áp phích và phần mô tả đến từ TMDB. Bạn có thể tạo mã API của riêng mình miễn phí.';

  @override
  String get accountTmdbLongToken =>
      'Đây là mã truy cập dài (access token) của TMDB. Hãy sao chép mã API ngắn hơn.';

  @override
  String get accountTmdbEnter => 'Nhập mã API TMDB';

  @override
  String get accountNuvioTmdbKey => 'Xóa mã API TMDB của Nuvio';

  @override
  String get accountNuvioTmdbKeyLine => 'Đã lưu trước đây cho plugin Nuvio';

  @override
  String get accountNuvioTmdbRemove => 'Xóa mã API TMDB của Nuvio?';

  @override
  String get accountNuvioTmdbRemoveBody =>
      'Khi đó, plugin Nuvio dùng chung mã API với phần còn lại của ứng dụng.';

  @override
  String accountSignInEnded(String service) {
    return 'Phiên đăng nhập $service của bạn đã hết hạn.';
  }

  @override
  String get accountSignInAgain => 'Đăng nhập lại trong Cài đặt › Tài khoản.';

  @override
  String get accountTrakt => 'Trakt';

  @override
  String get accountSimkl => 'Simkl';

  @override
  String get accountMyAnimeList => 'MyAnimeList';

  @override
  String get accountAniList => 'AniList';

  @override
  String get accountTracking => 'Đồng bộ lịch sử xem';

  @override
  String get accountSectionLine =>
      'Phụ đề, lịch sử xem, Debrid và nhiều mục khác';

  @override
  String get accountConnected => 'Đã kết nối';

  @override
  String get accountNotConnected => 'Chưa kết nối';

  @override
  String get accountEnded =>
      'Phiên đăng nhập này đã hết hạn. Hãy đăng nhập lại.';

  @override
  String get accountStuck =>
      'SkyStream không đọc được thông tin đăng nhập này. Hãy thử lại hoặc đăng nhập lại.';

  @override
  String get accountStuckKeyring =>
      'SkyStream không đọc được thông tin đăng nhập này. Hãy mở khóa chùm khóa của bạn hoặc đăng nhập lại.';

  @override
  String accountConnect(String service) {
    return 'Kết nối $service';
  }

  @override
  String accountCodeHelpOpen(String service) {
    return 'Mở trang của $service và cho phép SkyStream ở đó. Mã đã được điền sẵn.';
  }

  @override
  String get accountCodeHelpScan => 'Hoặc quét mã QR bằng điện thoại.';

  @override
  String get accountCodeHelpTv =>
      'Quét mã QR bằng điện thoại, hoặc mở địa chỉ trên bất kỳ thiết bị nào và nhập mã. Sau đó cho phép SkyStream ở đó.';

  @override
  String accountCodeOpen(String site) {
    return 'Mở $site';
  }

  @override
  String get accountCodeCopy => 'Sao chép mã';

  @override
  String get accountCodeAsking => 'Đang lấy mã…';

  @override
  String accountCodeWaiting(String service) {
    return 'Đang chờ $service…';
  }

  @override
  String accountCodeTrying(String service) {
    return 'Không thể kết nối với $service. Đang thử lại…';
  }

  @override
  String accountCodeNoBrowser(String address) {
    return 'Không mở được trình duyệt. Hãy mở $address trên bất kỳ thiết bị nào và nhập mã.';
  }

  @override
  String get accountCodeExpired => 'Mã đã hết hạn.';

  @override
  String get accountCodeNew => 'Lấy mã mới';

  @override
  String accountDeclined(String service) {
    return 'Bạn đã từ chối trên $service.';
  }

  @override
  String accountReadOnly(String service) {
    return '$service chỉ cấp quyền đọc nên không thể gửi gì. Hãy cho phép SkyStream cả quyền ghi.';
  }

  @override
  String accountWrongApp(String service) {
    return '$service không chấp nhận phiên bản SkyStream này. Một bản cập nhật có thể khắc phục được.';
  }

  @override
  String get accountNotKept =>
      'Thiết bị này không lưu được thông tin đăng nhập nên tài khoản chưa được kết nối.';

  @override
  String get accountNoOwnBrowser =>
      'Trình duyệt riêng của SkyStream không khởi động được.';

  @override
  String get accountNoOwnBrowserWindows =>
      'Trình duyệt riêng của SkyStream không khởi động được. Trên Windows 10, trình duyệt này cần WebView2 Runtime của Microsoft.';

  @override
  String accountNotConnectedTitle(String service) {
    return 'Không kết nối được tài khoản $service';
  }

  @override
  String accountIsConnected(String service) {
    return 'Đã kết nối $service.';
  }

  @override
  String get accountDisconnect => 'Ngắt kết nối';

  @override
  String accountDisconnectAsk(String service) {
    return 'Ngắt kết nối $service?';
  }

  @override
  String accountDisconnectBody(String service) {
    return 'Nội dung bạn đã xem vẫn được giữ trên $service.';
  }

  @override
  String accountDisconnectWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count lượt xem của bạn chưa được gửi và sẽ bị mất.',
    );
    return '$_temp0';
  }

  @override
  String accountEndedTitle(String service) {
    return 'Phiên đăng nhập $service của bạn đã hết hạn';
  }

  @override
  String accountStuckTitle(String service) {
    return 'Không đọc được thông tin đăng nhập $service';
  }

  @override
  String accountRenewBody(String service) {
    return 'Đăng nhập lại để tiếp tục đồng bộ nội dung bạn xem. Nếu bạn ngắt kết nối, nội dung bạn đã xem vẫn được giữ trên $service.';
  }

  @override
  String accountRenewWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count lượt xem của bạn chưa được gửi. Nếu ngắt kết nối, phần này sẽ bị mất.',
    );
    return '$_temp0';
  }

  @override
  String get accountRenew => 'Đăng nhập lại';

  @override
  String get playerTooHeavy => 'Video này quá nặng đối với thiết bị này.';

  @override
  String playerTooHeavyLighter(String options, String tab) {
    return 'Video này quá nặng đối với thiết bị này. Nhẹ hơn: $options › $tab';
  }

  @override
  String get playerReasonNotSafe =>
      'kết nối không an toàn, hãy kiểm tra ngày và giờ của thiết bị';

  @override
  String get playerReasonLinkGone => 'liên kết không còn hoạt động';

  @override
  String get playerPanelSourceSoftware => 'Được giải mã bằng phần mềm';

  @override
  String get playerPanelSourceChecked => 'Đã qua bước xác minh của trang web';

  @override
  String get playerPanelAudioUnread => 'Không đọc được kênh âm thanh';

  @override
  String get playerPanelAudioDelayKept => 'Đã ghi nhớ cho nội dung này';

  @override
  String get playerPanelTrackForced => 'Bắt buộc';

  @override
  String get playerPanelTrackSdh => 'SDH';

  @override
  String get playerPanelTrackCommentary => 'Lời bình';

  @override
  String get playerPanelSubtitleFailed => 'Không tải được · Thử lại';

  @override
  String get playerPanelSubtitleUnread => 'Không đọc được phụ đề';

  @override
  String get playerPanelSubtitleNoEpisode => 'Tập này không có trong tệp';

  @override
  String get playerPanelSubtitleNoPicker =>
      'Thiết bị này không có ứng dụng để chọn tệp';

  @override
  String get playerPanelSubtitleSecond => 'Phụ đề thứ hai';

  @override
  String get playerSearchAllLanguages => 'Tất cả ngôn ngữ';

  @override
  String get playerStyleStyled => 'Phụ đề có kiểu riêng';

  @override
  String get playerStyleAsMade => 'Kiểu gốc';

  @override
  String get playerStyleMine => 'Kiểu của tôi';

  @override
  String get playerStatsEngine => 'Lõi phát';

  @override
  String get playerStatsPicture => 'Hình ảnh';

  @override
  String get playerStatsVideo => 'Video';

  @override
  String get playerStatsHardware => 'phần cứng';

  @override
  String get playerStatsSoftware => 'phần mềm';

  @override
  String get playerStatsBuffer => 'Bộ đệm';

  @override
  String get playerStatsDropped => 'Khung hình bị rớt';

  @override
  String get playerStatsRow => 'Thống kê phát';

  @override
  String get playerStatsRowLine =>
      'Hiện bộ giải mã, tốc độ bit, bộ đệm và khung hình bị rớt trên phim';

  @override
  String get playerSeekPicturesRow => 'Hình xem trước trên thanh tiến trình';

  @override
  String get playerSubtitleLanguageAuto =>
      'Ngôn ngữ của ứng dụng, hoặc tiếng Anh nếu video không có';

  @override
  String playerStartupTrying(String source) {
    return 'Đang thử $source';
  }

  @override
  String get playerStartupChecking => 'Đang kiểm tra các nguồn…';

  @override
  String get playerStartupHeld => 'Chọn một nguồn';

  @override
  String get playerStartupChooseFile => 'Chọn một tệp';

  @override
  String playerStartupFiles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tệp',
    );
    return '$_temp0';
  }

  @override
  String get playerStartupTryAgain => 'Thử lại';

  @override
  String get playerStartupElsewhere => 'Mở bằng trình phát khác';

  @override
  String playerStartupElsewhereIn(String player) {
    return 'Mở bằng $player';
  }

  @override
  String playerStartupElsewhereLost(String player, String headers) {
    return '$player không gửi được $headers, mà nguồn này có thể cần đến.';
  }

  @override
  String playerStartupElsewhereOver(String player) {
    return '$player sẽ phát lại từ đầu.';
  }

  @override
  String playerStartupElsewhereMissing(String player) {
    return '$player không có trên thiết bị này.';
  }

  @override
  String playerStartupElsewhereFailed(String player) {
    return '$player không mở được liên kết.';
  }

  @override
  String get nuvioSearchForStreams => 'Tìm nguồn';

  @override
  String get stremioSearchAddons => 'Tìm trong add-on';

  @override
  String sourcesDebridSending(String service) {
    return 'Đang gửi magnet đến $service…';
  }

  @override
  String get sourcesDebridReading => 'Đang đọc nội dung torrent…';

  @override
  String sourcesDebridPreparing(String service) {
    return '$service: đang chuẩn bị…';
  }

  @override
  String sourcesDebridFetching(String service, int percent) {
    return '$service: đang tải xuống $percent%';
  }

  @override
  String get sourcesDebridUnlocking => 'Đang mở khóa liên kết direct…';

  @override
  String get titleForgetFailed => 'Không thể xóa nội dung này khỏi lịch sử';

  @override
  String get titleStillLoading => 'Vẫn đang tải. Lần này lâu hơn bình thường.';

  @override
  String get titleOpening => 'Đang mở…';

  @override
  String get titleBookmarked => 'Đã lưu';

  @override
  String get titleNameCopied => 'Đã sao chép vào bảng nhớ tạm';

  @override
  String titleRuntimeShort(int count) {
    return '$count phút';
  }

  @override
  String titleRuntimeHours(int hours) {
    return '$hours giờ';
  }

  @override
  String titleRuntimeLong(int hours, int minutes) {
    return '$hours giờ $minutes phút';
  }

  @override
  String titleEpisodeOfSeason(int number, int season) {
    return 'Tập $number của Mùa $season';
  }

  @override
  String get titleNextEpisode => 'Tập tiếp theo';

  @override
  String titleAirsIn(String episode) {
    return '$episode phát sóng sau';
  }

  @override
  String get titleAiringNow => 'Đang phát sóng';

  @override
  String titleDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days ngày',
    );
    return '$_temp0';
  }

  @override
  String titleHours(int hours) {
    return '$hours giờ';
  }

  @override
  String get titleSortAscending => 'Sắp xếp tập: tăng dần';

  @override
  String get titleSortDescending => 'Sắp xếp tập: giảm dần';

  @override
  String titleSpokenRange(int from, int to) {
    return 'Tập $from đến $to';
  }

  @override
  String titleChangeRange(String episodes) {
    return '$episodes, đổi phạm vi';
  }

  @override
  String titlePlaySpecial(String label, int episode) {
    return '$label tập đặc biệt $episode';
  }

  @override
  String titleSpecialNumber(int episode) {
    return 'Tập đặc biệt $episode';
  }

  @override
  String get titleMarkWatched => 'Đánh dấu là đã xem';

  @override
  String get titleMarkUnwatched => 'Đánh dấu là chưa xem';

  @override
  String get titleMarkUpTo => 'Đánh dấu là đã xem đến hết tập này';

  @override
  String titleMarkedWatched(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Đã đánh dấu $countString tập là đã xem',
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
      other: 'Đã đánh dấu $countString tập là chưa xem',
    );
    return '$_temp0';
  }

  @override
  String titleUndoMarks(String what) {
    return 'Hoàn tác: $what';
  }

  @override
  String titleUndoIsAbove(String what) {
    return '$what. Nút Hoàn tác nằm phía trên danh sách tập.';
  }

  @override
  String get titleMarksUndone => 'Đã hoàn tác';

  @override
  String get titleUndoFailed => 'Không thể hoàn tác. Hãy thử lại.';

  @override
  String titleMarkNoSeason(String season) {
    return 'Không thể tải $season. Trạng thái đã xem không thay đổi.';
  }

  @override
  String get titleMarksNotSaved =>
      'Không thể lưu. Trạng thái đã xem không thay đổi.';

  @override
  String titleLoadingSeason(String season) {
    return 'Đang tải $season…';
  }

  @override
  String get titleSelectEpisodes => 'Chọn nhiều tập';

  @override
  String get titleSelectThis => 'Chọn';

  @override
  String titleSelectedCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Đã chọn $countString';
  }

  @override
  String get titleSelectAll => 'Chọn tất cả';

  @override
  String titleSelectWhole(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Tất cả $countString';
  }

  @override
  String get titleSelectSeasons => 'Tất cả các mùa';

  @override
  String get titleStopSelecting => 'Dừng chọn';

  @override
  String get titleUnwatched => 'Chưa xem';

  @override
  String titleSelectNoSeason(String season) {
    return 'Không thể tải $season. Không có tập nào được chọn thêm.';
  }

  @override
  String get titleFiller => 'Filler';

  @override
  String get titleRecap => 'Tập tóm tắt';

  @override
  String get titleSkipFiller => 'Bỏ qua tập filler';

  @override
  String get titleSkipFillerLine => 'Tập filler và tóm tắt';

  @override
  String get titleCast => 'Diễn viên';

  @override
  String titleCastVoice(String name) {
    return 'Lồng tiếng: $name';
  }

  @override
  String get titleTrailers => 'Trailer & video bổ sung';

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
      other: '$asked nhà cung cấp',
    );
    return '$having/$_temp0';
  }

  @override
  String titleSourcesSearched(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Đã tìm trong $count nhà cung cấp',
    );
    return '$_temp0';
  }

  @override
  String titleSourcesUnanswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count nhà cung cấp không phản hồi',
    );
    return '$_temp0';
  }

  @override
  String get titleSourcesSearching => 'Đang tìm trong các nhà cung cấp của bạn';

  @override
  String get titleMoreLikeThis => 'Nội dung tương tự';

  @override
  String get nuvioChooseEpisode => 'Chọn một tập';

  @override
  String nuvioScraperCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count scraper',
    );
    return '$_temp0';
  }

  @override
  String stremioSearchAddonsForEpisode(int season, int episode) {
    return 'Tìm trong add-on: M$season T$episode';
  }

  @override
  String stremioAddonCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count add-on',
    );
    return '$_temp0';
  }

  @override
  String sourcesCountNotSaved(int count, int others) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count nguồn',
    );
    return '$_temp0, $others không thể tải xuống';
  }

  @override
  String get titleTorrentsStay =>
      'Trên thiết bị này, torrent phát bằng trình phát tích hợp.';

  @override
  String titleTorrentRefused(String player) {
    return 'Hệ thống không cho SkyStream chạy phía sau $player, nên nội dung này đã mở bằng trình phát tích hợp.';
  }

  @override
  String titleTorrentUnclear(String player) {
    return 'Torrent này có nhiều video và $player không thể hỏi bạn muốn xem video nào, nên torrent đã mở bằng trình phát tích hợp.';
  }

  @override
  String get sourcesByHand => 'Tìm thủ công';

  @override
  String get sourcesByHandHelp =>
      'Nhập tên phim hoặc ID TMDB. Chỉ tìm lại trong các scraper Nuvio.';

  @override
  String get sourcesByHandField => 'Tên phim hoặc ID TMDB';

  @override
  String get sourcesByHandNeedsKey =>
      'Khi không có mã API TMDB, chỉ dùng được ID, chẳng hạn tmdb:603.';

  @override
  String get sourcesByHandImdbNeedsKey =>
      'ID IMDb cần có mã API TMDB. ID TMDB thì không cần.';

  @override
  String get sourcesByHandIsFilm =>
      'Địa chỉ đó là của phim điện ảnh, còn đây là phim bộ.';

  @override
  String get sourcesByHandIsSeries =>
      'Địa chỉ đó là của phim bộ, còn đây là phim điện ảnh.';

  @override
  String get sourcesByHandFailed =>
      'Không thể tra cứu trên TMDB. Bạn vẫn dùng được ID.';

  @override
  String sourcesByHandId(String id) {
    return 'ID TMDB $id';
  }

  @override
  String get sourcesByHandReset => 'Đặt lại';

  @override
  String sourcesSearchingFor(String title) {
    return 'Đang tìm: $title';
  }

  @override
  String get titleFindStreams => 'Xem các nguồn';

  @override
  String get titleDirectLinks => 'Nguồn khác';

  @override
  String get titleDirectFromScrapers =>
      'Nguồn tìm theo ID TMDB, tốt nhất xếp trước.';

  @override
  String get titleDirectFromAddons =>
      'Từ các add-on của bạn, tốt nhất xếp trước.';

  @override
  String get titleDirectFromBoth =>
      'Từ các add-on và scraper của bạn, tốt nhất xếp trước.';

  @override
  String get titleStreamsFromAddons => 'Nguồn từ các add-on bạn đã bật';

  @override
  String get titleNoAddonHasIt =>
      'Không add-on nào của bạn có nguồn cho nội dung này.';

  @override
  String get titleNoDirectNotLinked =>
      'Anime này chưa được liên kết với TMDB nên không thể tìm thêm nguồn.';

  @override
  String get titleNoDirectNeedsKey =>
      'Ứng dụng không có mã API TMDB nên không thể tìm thêm nguồn.';

  @override
  String get titleNoDirectKeyRefused =>
      'TMDB từ chối mã API nên không thể tìm thêm nguồn.';

  @override
  String get titleNoDirectUnreachable =>
      'Không thể kết nối với TMDB nên không thể tìm thêm nguồn.';

  @override
  String get titleDetailRelease => 'Phát hành';

  @override
  String get titleDetailAwards => 'Giải thưởng';

  @override
  String get titleDetailAddon => 'Add-on';

  @override
  String get titleDetailImdbId => 'ID IMDb';

  @override
  String get titleStatusRumored => 'Tin đồn';

  @override
  String get titleStatusPlanned => 'Đã lên kế hoạch';

  @override
  String get titleStatusInProduction => 'Đang sản xuất';

  @override
  String get titleStatusPostProduction => 'Hậu kỳ';

  @override
  String get titleStatusReleased => 'Đã phát hành';

  @override
  String get titleStatusReturning => 'Còn tiếp tục';

  @override
  String get titleStatusEnded => 'Đã kết thúc';

  @override
  String get titleStatusPilot => 'Tập thử nghiệm';

  @override
  String get titleStatusNotReleased => 'Chưa phát hành';

  @override
  String get titleStatusOnHiatus => 'Tạm ngưng';

  @override
  String titleCreditDirector(String names) {
    return 'Đạo diễn: $names';
  }

  @override
  String titleCreditCreator(String names) {
    return 'Người sáng tạo: $names';
  }

  @override
  String titleCreditWriter(String names) {
    return 'Biên kịch: $names';
  }

  @override
  String titleNamesAndOthers(String names, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$names và $count người khác',
    );
    return '$_temp0';
  }

  @override
  String get downloadIsQueued => 'Trong hàng đợi tải xuống';

  @override
  String get downloadIsStarting => 'Đang bắt đầu tải xuống';

  @override
  String downloadIsRunning(String percent) {
    return 'Đang tải xuống $percent';
  }

  @override
  String get downloadIsPaused => 'Đã tạm dừng tải xuống';

  @override
  String get downloadIsWaiting => 'Đang chờ để tải xuống';

  @override
  String downloadPercentSpoken(int percent) {
    final intl.NumberFormat percentNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String percentString = percentNumberFormat.format(percent);

    return '$percentString phần trăm';
  }

  @override
  String get titleDetailWriter => 'Biên kịch';

  @override
  String get titleProduction => 'Sản xuất';

  @override
  String titleTagline(String tagline) {
    return '“$tagline”';
  }

  @override
  String get titleSelectSource => 'Chọn nguồn';

  @override
  String get titleDownloadChecking => 'Đang kiểm tra…';

  @override
  String get titleDownloadSizeUnknown => 'Không rõ kích thước';

  @override
  String get titleDownloadToUsual =>
      'Sẽ được lưu vào thư mục Tải xuống của bạn';

  @override
  String titleDownloadToFolder(String folder) {
    return 'Sẽ được lưu vào $folder';
  }

  @override
  String get titleDownloadToApp =>
      'Sẽ được lưu trong thư mục riêng của SkyStream';

  @override
  String get titleDownloadNone =>
      'Không nguồn nào trong số này tải xuống được.';

  @override
  String get titleDownloadBegun => 'Đã bắt đầu tải xuống';

  @override
  String titleDownloadMore(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Sau đó là $countString tập nữa, từ nguồn tương tự',
    );
    return '$_temp0';
  }

  @override
  String titleDownloadFirstOf(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Tập đầu trong $countString tập';
  }

  @override
  String titleDownloadsBegun(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Đang tải xuống $countString tập',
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

    return 'Chỉ thêm được $countString/$totalString tập vào danh sách tải xuống.';
  }

  @override
  String get titleDownloadOpenSettings => 'Mở cài đặt hệ thống';

  @override
  String get titleNoEpisodesNotLinked =>
      'Anime này chưa được liên kết với TMDB nên không thể liệt kê các tập.';

  @override
  String get titleNoEpisodesNeedsKey =>
      'Ứng dụng không có mã API TMDB nên không thể liệt kê các tập.';

  @override
  String get titleNoEpisodesKeyRefused =>
      'TMDB từ chối mã API nên không thể liệt kê các tập.';

  @override
  String get titleNoEpisodesUnreachable =>
      'Không thể kết nối với TMDB nên không thể liệt kê các tập.';

  @override
  String get titleCopyOutOfReach =>
      'Không thể truy cập bản đã tải xuống. Thẻ nhớ hoặc ổ đĩa đã được kết nối chưa?';

  @override
  String get titleSelectEpisode => 'Chọn tập';

  @override
  String get playerReasonLinkNotRenewed =>
      'liên kết đã hết hạn và không lấy được liên kết mới';

  @override
  String get extFilesMissing => 'Bị thiếu tệp';

  @override
  String get extFaultEmpty => 'Nhập địa chỉ hoặc mã';

  @override
  String get extFaultEmptyAddress => 'Nhập địa chỉ';

  @override
  String get extFaultBadAddress =>
      'Đó không phải là địa chỉ web, cũng không phải là mã';

  @override
  String get extFaultNoAddress => 'Đó không phải là địa chỉ web';

  @override
  String get extFaultUnknownCode =>
      'Không kho lưu trữ nào có mã đó. Hãy kiểm tra lại cách viết.';

  @override
  String get extFaultCodeServiceBusy =>
      'Dịch vụ tra mã đang bận. Hãy thử lại sau một phút, hoặc nhập địa chỉ của kho lưu trữ.';

  @override
  String extFaultWebPage(String what) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'Địa chỉ đó mở ra một trang web. Địa chỉ của add-on dẫn đến một tệp, thường là manifest.json.',
      'other': 'Địa chỉ đó mở ra một trang web. Địa chỉ của kho lưu trữ dẫn đến một tệp, thường có đuôi .json.',
    });
    return '$_temp0';
  }

  @override
  String extFaultNotARepository(String what) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'Có một tệp ở địa chỉ đó, nhưng không phải là add-on',
      'other': 'Có một tệp ở địa chỉ đó, nhưng không phải là kho lưu trữ',
    });
    return '$_temp0';
  }

  @override
  String get extFaultBroken =>
      'Tệp bị hỏng và không đọc được. Chỉ chủ sở hữu mới sửa được.';

  @override
  String get extFaultChangedKind =>
      'Địa chỉ này hiện chứa nội dung khác trước. Hãy xóa rồi thêm lại.';

  @override
  String get extFollowAgain =>
      'Địa chỉ này giờ chỉ có một kho lưu trữ, không phải danh sách. Hãy bỏ theo dõi rồi thêm lại.';

  @override
  String get extFaultEmptyList => 'Danh sách không có gì để cài đặt';

  @override
  String extFaultTooMany(String count) {
    return 'Danh sách quá dài đối với ứng dụng này (tối đa $count mục)';
  }

  @override
  String extFaultNoHost(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': 'Không tìm thấy $host. Hãy kiểm tra kết nối và địa chỉ.',
      'other': 'Không tìm thấy địa chỉ đó. Hãy kiểm tra địa chỉ và kết nối.',
    });
    return '$_temp0';
  }

  @override
  String extFaultNoConnection(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes':
          'Không thể kết nối với $host. Hãy kiểm tra kết nối hoặc thử lại sau.',
      'other': 'Không thể kết nối. Hãy kiểm tra kết nối hoặc thử lại sau.',
    });
    return '$_temp0';
  }

  @override
  String extFaultTimeout(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host mất quá nhiều thời gian để phản hồi. Hãy thử lại sau.',
      'other': 'Mất quá nhiều thời gian để phản hồi. Hãy thử lại sau.',
    });
    return '$_temp0';
  }

  @override
  String extFaultInsecure(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes':
          'Kết nối với $host không an toàn. Hãy kiểm tra ngày và giờ của thiết bị.',
      'other': 'Kết nối không an toàn. Hãy kiểm tra ngày và giờ của thiết bị.',
    });
    return '$_temp0';
  }

  @override
  String extFaultGithubProxy(String reason) {
    return '$reason Nếu GitHub bị chặn ở nơi bạn sống, hãy bật Proxy GitHub.';
  }

  @override
  String get extFaultNotFound => 'Không có gì ở địa chỉ đó';

  @override
  String extFaultRefused(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host từ chối phản hồi ứng dụng này',
      'other': 'Máy chủ từ chối phản hồi ứng dụng này',
    });
    return '$_temp0';
  }

  @override
  String extFaultRateLimited(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host yêu cầu chờ một lúc. Hãy thử lại sau vài phút.',
      'other': 'Máy chủ yêu cầu chờ một lúc. Hãy thử lại sau vài phút.',
    });
    return '$_temp0';
  }

  @override
  String extFaultServerError(String known, String host, String number) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host hiện đang gặp sự cố (lỗi $number). Hãy thử lại sau.',
      'other': 'Máy chủ hiện đang gặp sự cố (lỗi $number). Hãy thử lại sau.',
    });
    return '$_temp0';
  }

  @override
  String extFaultTooLarge(String size) {
    return 'Quá lớn để tải (tối đa $size)';
  }

  @override
  String get extFaultNoRoom =>
      'Tổng kích thước các kho lưu trữ của bạn quá lớn. Hãy xóa bớt một kho trước.';

  @override
  String get extFaultBadDownload => 'Tệp tải xuống bị hỏng';

  @override
  String get extFaultWrongPlugin =>
      'Tệp tải xuống là một tiện ích khác với tiện ích trong danh sách nên không được cài đặt';

  @override
  String get extFaultNameClash =>
      'Một tiện ích đã cài đặt đang dùng cùng tên thư mục';

  @override
  String get extFaultReservedName =>
      'Tên này dành riêng cho ứng dụng nên không thể cài đặt';

  @override
  String get extFaultNoSpace => 'Thiết bị này đã hết dung lượng';

  @override
  String get extFaultMemory => 'Cần nhiều RAM hơn mức thiết bị này có thể cấp';

  @override
  String get extFaultHung =>
      'Đã hai lần ngừng phản hồi. Sẽ được thử lại khi ứng dụng khởi động lần sau.';

  @override
  String get extFaultLoadFailed => 'Không thể tải';

  @override
  String extFaultLoadFailedWhy(String words) {
    return 'Không thể tải: $words';
  }

  @override
  String get playerPipRowOn =>
      'Video cũng tiếp tục phát trong cửa sổ nhỏ khi bạn rời ứng dụng';

  @override
  String get playerPictureInPicture => 'Hình trong hình';

  @override
  String get playerInPictureInPicture => 'Đang phát ở chế độ hình trong hình';

  @override
  String get playerBringPictureBack => 'Đưa hình ảnh trở lại';

  @override
  String playerSpokenLeft(String time, String length) {
    return 'Còn $time trên tổng $length';
  }

  @override
  String get playerShowTimeLeft => 'Hiện thời gian còn lại';

  @override
  String get playerShowTimePlayed => 'Hiện thời gian đã phát';

  @override
  String get playerAutoplayNextTitle => 'Tự động phát tập tiếp theo';

  @override
  String get playerAutoplayNextOn =>
      'Tập tiếp theo tự động phát khi một tập kết thúc';

  @override
  String get playerAutoplayNextOff =>
      'Tập tiếp theo được gợi ý chứ không tự động phát';

  @override
  String get settingsSkipFillerLine =>
      'Tự động bỏ qua tập filler và tóm tắt trong anime';

  @override
  String get playerBufferLength => 'Độ dài bộ đệm';

  @override
  String playerBufferLengthUpTo(int minutes) {
    return 'Tối đa $minutes phút';
  }

  @override
  String get playerBufferLengthNote =>
      'Bộ đệm dài hơn giúp vượt qua những lúc kết nối chập chờn. RAM quyết định giới hạn: hình ảnh càng đẹp thì số phút chứa được càng ít.';

  @override
  String playerBufferLengthUpToHls(int minutes) {
    return 'Tối đa $minutes phút, video HLS tối đa 2 phút';
  }

  @override
  String get playerDecoder => 'Bộ giải mã';

  @override
  String get playerDecoderAutoLine => 'Phù hợp với thiết bị này';

  @override
  String get playerDecoderDeviceFirst => 'Ưu tiên thiết bị';

  @override
  String get playerDecoderDeviceFirstLine =>
      'Ứng dụng giải mã những gì thiết bị không giải mã được';

  @override
  String get playerDecoderAppFirst => 'Ưu tiên ứng dụng';

  @override
  String get playerDecoderAppFirstLine =>
      'Hãy thử khi hình ảnh bị lỗi. Tốn điện hơn';

  @override
  String get playerDecoderDeviceOnly => 'Chỉ thiết bị';

  @override
  String get playerDecoderDeviceOnlyLine =>
      'Những gì thiết bị không giải mã được sẽ không phát';

  @override
  String get playerDecoderAppSound =>
      'Hình ảnh do thiết bị, âm thanh do ứng dụng';

  @override
  String get playerDecoderAppSoundLine =>
      'Hãy thử khi không có tiếng hoặc tiếng bị ngắt quãng';

  @override
  String get playerDecoderDeviceSound =>
      'Hình ảnh do thiết bị, âm thanh ưu tiên thiết bị';

  @override
  String get playerDecoderDeviceSoundLine =>
      'Ứng dụng chỉ giải mã âm thanh mà thiết bị không giải mã được';

  @override
  String get playerDecoderSwitchOn =>
      'Card đồ họa giải mã video, giúp tiết kiệm điện';

  @override
  String get playerDecoderSwitchOff =>
      'Bộ xử lý giải mã video. Cách này có thể hữu ích khi hình ảnh bị lỗi';

  @override
  String get playerNightMode => 'Âm thanh ban đêm';

  @override
  String get playerNightModeLine =>
      'Tăng âm lượng lời thoại nhỏ và giảm âm lượng cảnh ồn';

  @override
  String get playerNightModeNotHls =>
      'Tăng âm lượng lời thoại nhỏ và giảm âm lượng cảnh ồn, trừ video HLS';

  @override
  String get playerPassthrough => 'Truyền thẳng âm thanh';

  @override
  String get playerPassthroughAutoLine =>
      'TV hoặc đầu thu nhận âm thanh gốc, chẳng hạn Dolby, nếu phát được';

  @override
  String get playerPassthroughOffLine =>
      'Thiết bị này giải mã âm thanh. Hãy thử khi bạn không nghe thấy gì';

  @override
  String get playerPassthroughNightMode =>
      'Không dùng khi Âm thanh ban đêm đang bật';

  @override
  String get playerPassthroughAppSound =>
      'Không dùng khi ứng dụng giải mã âm thanh';

  @override
  String get playerAdvanced => 'Nâng cao';

  @override
  String get playerToneMapping => 'Ánh xạ tông màu';

  @override
  String get playerToneMappingNote =>
      'Cách hiển thị video HDR trên màn hình không có HDR. Hãy thử kiểu khác khi phim quá tối hoặc quá nhạt màu.';

  @override
  String get playerDeinterlace => 'Khử xen kẽ';

  @override
  String get playerDeinterlaceNote =>
      'Loại bỏ các đường kẻ mảnh trên hình của bản ghi TV khi có chuyển động.';

  @override
  String get playerBackgroundAudio => 'Tiếp tục phát trong nền';

  @override
  String get playerBackgroundAudioLine =>
      'Bạn vẫn nghe được video khi mở ứng dụng khác hoặc tắt màn hình';

  @override
  String get settingsCrashNotice => 'SkyStream đã đóng đột ngột.';

  @override
  String settingsCrashNoticeWay(String settings, String section, String page) {
    return 'Lưu báo cáo: $settings › $section › $page.';
  }

  @override
  String get settingsCrashNoticeShare => 'Chia sẻ báo cáo';

  @override
  String get settingsCrashNoticeSave => 'Lưu báo cáo…';

  @override
  String get settingsResetAlso =>
      'Nội dung tải xuống, cùng thông tin đăng nhập dịch vụ đồng bộ và debrid, được giữ lại. Tài khoản phụ đề và mã API của riêng bạn sẽ bị xóa khỏi ứng dụng.';

  @override
  String get settingsResetConfirm => 'Xóa';

  @override
  String get settingsResetClearing => 'Đang xóa…';

  @override
  String get settingsResetDone => 'Đã xóa cài đặt, mục Đã lưu và lịch sử.';

  @override
  String get settingsResetRefused =>
      'Không thể xóa dữ liệu. Không có gì thay đổi.';

  @override
  String get settingsResetNeedsRoom => 'Có thể cần thêm dung lượng trống.';

  @override
  String get settingsResetPartly => 'Một số dữ liệu chưa xóa được.';

  @override
  String get settingsResetAgain =>
      'Hãy khởi động lại SkyStream rồi thử lại. Có thể cần thêm dung lượng trống.';

  @override
  String get settingsFactoryStays =>
      'Nội dung đã tải xuống xong vẫn ở trên thiết bị này, nhưng SkyStream không còn liệt kê nữa. SkyStream sẽ đóng khi hoàn tất. Hãy mở lại để bắt đầu lại từ đầu.';

  @override
  String get settingsFactorySure => 'Tôi hiểu thao tác này không thể hoàn tác';

  @override
  String get settingsFactoryStopped =>
      'Quá trình khôi phục đã dừng. Các mục tải xuống dở dang có thể đã mất, mọi thứ khác vẫn như cũ. Hãy giải phóng dung lượng rồi thử lại.';

  @override
  String get settingsFactoryDownloads =>
      'Không thể xóa các mục tải xuống dở dang.';

  @override
  String get settingsFactoryDownloadsOff =>
      'Tính năng tải xuống sẽ hoạt động trở lại khi bạn khởi động lại SkyStream.';

  @override
  String get settingsFactorySignIns =>
      'Không thể xóa thông tin đăng nhập của bạn: trình quản lý mật khẩu của hệ thống đang bị khóa hoặc không phản hồi.';

  @override
  String get settingsFactoryRest => 'Xóa phần còn lại';

  @override
  String get settingsFactoryRefused =>
      'Android không cho SkyStream xóa dữ liệu của mình. Bạn có thể tự xóa trong trang thông tin ứng dụng của Android: mở Bộ nhớ, rồi chọn Xóa dữ liệu.';

  @override
  String get settingsFactoryOpenSettings => 'Mở thông tin ứng dụng';

  @override
  String get settingsFactoryDone =>
      'Đã xong. Hãy mở lại SkyStream để bắt đầu lại từ đầu.';

  @override
  String get settingsFactoryUnfinished =>
      'SkyStream chưa xóa được mọi thứ. Có thể một ứng dụng khác vẫn đang mở một tệp.';

  @override
  String get settingsResetOnly => 'Đặt lại cài đặt';

  @override
  String get settingsResetOnlyLine =>
      'Cài đặt của bạn trở về mặc định, và thông tin đăng nhập được lưu cùng cài đặt sẽ bị xóa. Mọi thứ khác được giữ lại.';

  @override
  String get settingsSearch => 'Tìm trong cài đặt';

  @override
  String get settingsLogs => 'Nhật ký';

  @override
  String get settingsLogsNote =>
      'Những gì ứng dụng đã làm gần đây, mới nhất ở trên cùng. Báo cáo cũng gồm phần này, cùng các sự cố gần đây và loại thiết bị. Báo cáo có thể chứa tên phim, trang web và thư mục; mật khẩu và mã API đã được loại bỏ.';

  @override
  String get settingsLogsEmpty => 'Chưa có gì trong nhật ký.';

  @override
  String get settingsReportSaveAs => 'Lưu…';

  @override
  String get settingsReportSave => 'Lưu báo cáo';

  @override
  String get settingsReportSaveLine =>
      'Dưới dạng tệp văn bản trong Download/Skystream';

  @override
  String settingsReportSaved(String file) {
    return 'Đã lưu thành $file';
  }

  @override
  String get settingsReportFailed => 'Không thể ghi báo cáo.';

  @override
  String get settingsReportNotAllowed =>
      'SkyStream không được phép ghi tệp ở đây. Hãy cấp quyền trong phần cài đặt của thiết bị.';

  @override
  String settingsLicenceCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count giấy phép',
    );
    return '$_temp0';
  }

  @override
  String get settingsPoweredByFlutter => 'Được xây dựng bằng Flutter';

  @override
  String get settingsLicencesUnread => 'Không thể đọc các giấy phép.';

  @override
  String get settingsStorage => 'Dung lượng & đặt lại';

  @override
  String get settingsCacheNotCleared => 'Một phần bộ nhớ đệm chưa xóa được.';

  @override
  String updateYouHave(String version) {
    return 'Bạn đang dùng $version';
  }

  @override
  String get updateWhatsNew => 'Có gì mới';

  @override
  String get updateHide => 'Ẩn';

  @override
  String get updateHideLine =>
      'Nút Quay lại: ẩn cửa sổ này. Quá trình tải xuống vẫn tiếp tục.';

  @override
  String updateReady(String version) {
    return 'SkyStream $version đã sẵn sàng để cài đặt.';
  }

  @override
  String updateReadyWay(String settings, String about) {
    return 'Mở $settings › $about để cài đặt.';
  }

  @override
  String get updateNotAllowed =>
      'SkyStream chưa được phép cài đặt ứng dụng. Hãy cấp quyền rồi thử lại.';

  @override
  String get updateNotOpened => 'Không mở được trình cài đặt. Hãy thử lại.';

  @override
  String get updateGone => 'Tệp đã tải xuống không còn nữa. Hãy tải xuống lại.';

  @override
  String get updateStopped => 'Quá trình tải xuống đã dừng. Hãy thử lại.';

  @override
  String get updateNoNetwork =>
      'Không thể tải xuống bản cập nhật: không có mạng.';

  @override
  String get updateDamaged => 'Tệp nhận được bị hỏng. Hãy thử lại.';

  @override
  String updateNoRoom(String size) {
    return 'Không đủ dung lượng: bản cập nhật cần $size.';
  }

  @override
  String get updateNoFile =>
      'Bản phát hành này không có tệp cho thiết bị của bạn.';

  @override
  String get updateOpenPage => 'Mở trang phát hành';

  @override
  String updateUpToDate(String when) {
    return 'Đã là bản mới nhất · kiểm tra: $when';
  }

  @override
  String updateIsAvailable(String version) {
    return 'Đã có SkyStream $version';
  }

  @override
  String updateComing(String percent) {
    return 'Đang tải xuống · $percent';
  }

  @override
  String get updateReadyLine => 'Sẵn sàng cài đặt';

  @override
  String get updateChecking => 'Đang kiểm tra…';

  @override
  String get updateNeverChecked => 'Chưa kiểm tra';

  @override
  String get updateCheckNoNetwork => 'Không thể kiểm tra: không có mạng';

  @override
  String get updateCheckNoAnswer => 'Không thể kiểm tra: GitHub không phản hồi';

  @override
  String get updateCheckTooMany =>
      'Không thể kiểm tra: quá nhiều yêu cầu. Hãy thử lại sau.';

  @override
  String get updateCheckUnread =>
      'Không thể kiểm tra: không đọc được phản hồi của GitHub';

  @override
  String get providersAllOff => 'Các nhà cung cấp của bạn đang tắt';

  @override
  String get providersAllOffBody =>
      'Hãy bật một nhà cung cấp trong Tiện ích mở rộng.';

  @override
  String get playerKeepRunningChannel => 'Torrent trong trình phát khác';

  @override
  String get playerKeepRunningTitle => 'SkyStream vẫn đang chạy';

  @override
  String get playerKeepRunningText =>
      'Trình phát kia nhận video từ đây. Nhấn “Dừng” thì bên đó cũng dừng.';

  @override
  String get playerKeepRunningStop => 'Dừng';

  @override
  String extFaultOtherSystem(String what, String system, String page) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'Đây là add-on $system. Hãy thêm trong $page.',
      'other': 'Đây là kho lưu trữ $system. Hãy thêm trong $page.',
    });
    return '$_temp0';
  }

  @override
  String get extHubChecking => 'Đang kiểm tra…';

  @override
  String extHubCheckingOf(int done, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: 'Đang kiểm tra $done/$total kho lưu trữ…',
      one: 'Đang kiểm tra $total kho lưu trữ…',
    );
    return '$_temp0';
  }

  @override
  String extHubUpdating(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Đang cập nhật $count nhà cung cấp…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOffline => 'Ngoại tuyến · nhà cung cấp vẫn chạy';

  @override
  String extHubAttention(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count mục cần chú ý',
    );
    return '$_temp0';
  }

  @override
  String extHubNotCheckedOne(String name) {
    return 'Không thể kiểm tra $name';
  }

  @override
  String extHubNotCheckedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Không thể kiểm tra $count kho lưu trữ',
    );
    return '$_temp0';
  }

  @override
  String extHubUpdated(int count) {
    return '$count đã cập nhật';
  }

  @override
  String get extHubUpToDate => 'Đã là bản mới nhất';

  @override
  String get extHubAutomatic => 'Tự động cập nhật';

  @override
  String get extNotChecked => 'Chưa kiểm tra';

  @override
  String extChecked(String when) {
    return 'kiểm tra: $when';
  }

  @override
  String get extAgoNow => 'vừa xong';

  @override
  String extAgoMinutes(int count) {
    return '$count phút trước';
  }

  @override
  String extAgoHours(int count) {
    return '$count giờ trước';
  }

  @override
  String extAgoDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ngày trước',
    );
    return '$_temp0';
  }

  @override
  String get extRowInstalling => 'Đang cài đặt…';

  @override
  String extRowUpdatingTo(String version) {
    return 'Đang cập nhật lên $version…';
  }

  @override
  String get extRowUpdating => 'Đang cập nhật…';

  @override
  String get extRowRemoving => 'Đang gỡ…';

  @override
  String get extRowLoading => 'Đang tải…';

  @override
  String get extRowInstallFailed => 'Không cài đặt được';

  @override
  String extRowUpdateFailedTo(String version) {
    return 'Cập nhật lên $version thất bại';
  }

  @override
  String get extRowUpdateFailed => 'Cập nhật thất bại';

  @override
  String get extRowRemoveFailed => 'Không gỡ được';

  @override
  String extRowUpdatedTo(String version) {
    return 'Đã cập nhật lên $version';
  }

  @override
  String get extRowUpdated => 'Đã cập nhật';

  @override
  String get extRowRemoved => 'Đã gỡ';

  @override
  String extRowNewer(String version) {
    return 'Đã có phiên bản $version';
  }

  @override
  String extCheckRunning(String host) {
    return 'Đang xác minh với $host…';
  }

  @override
  String extCheckUnreachable(String host) {
    return 'Không thể truy cập $host';
  }

  @override
  String extCheckBlocked(String host) {
    return '$host chặn ứng dụng này';
  }

  @override
  String extCheckElsewhere(String host) {
    return '$host dẫn đến trang web khác';
  }

  @override
  String extCheckNotCleared(String host) {
    return '$host vẫn yêu cầu xác minh';
  }

  @override
  String get extCheckOutdated => 'Cần Android System WebView mới hơn';

  @override
  String extCheckRefused(String host) {
    return '$host vẫn từ chối ứng dụng này';
  }

  @override
  String extCheckKeepsAsking(String host) {
    return '$host liên tục yêu cầu xác minh';
  }

  @override
  String get extInstallCopy => 'Cài đặt bản này';

  @override
  String extInstallNamed(String name) {
    return 'Cài đặt $name';
  }

  @override
  String extInstallCopyNamed(String name) {
    return 'Cài đặt bản này của $name';
  }

  @override
  String get extNotInAnyRepository => 'Không có trong kho lưu trữ nào';

  @override
  String get extBadgeDown => 'Đang lỗi';

  @override
  String get extBadgeSlow => 'Chậm';

  @override
  String get extBadgeBeta => 'Beta';

  @override
  String get extBadgeNew => 'Mới';

  @override
  String extCountProviders(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString nhà cung cấp',
    );
    return '$_temp0';
  }

  @override
  String extCountInstalled(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString đã cài đặt';
  }

  @override
  String extCountNew(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString mới';
  }

  @override
  String get extRepoEmpty => 'Danh sách trống';

  @override
  String get extRepoFailed => 'Không tải được';

  @override
  String extRepoFrom(String name) {
    return 'Từ $name';
  }

  @override
  String extCollectionFollows(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Đang theo dõi $countString kho lưu trữ',
    );
    return '$_temp0';
  }

  @override
  String get extSectionListed => 'Trong kho lưu trữ';

  @override
  String extSearchHint(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Tìm trong $countString nhà cung cấp',
      zero: 'Tìm nhà cung cấp',
    );
    return '$_temp0';
  }

  @override
  String extNoMatch(String query) {
    return 'Không có nhà cung cấp nào khớp với “$query”';
  }

  @override
  String get extNothingInstalled =>
      'Chưa cài đặt gì. Mở một kho lưu trữ bên dưới để cài đặt nhà cung cấp.';

  @override
  String get extFirstRunTitle => 'Thêm kho lưu trữ để có nhà cung cấp';

  @override
  String get extFirstRunBody =>
      'Kho lưu trữ liệt kê các nhà cung cấp bạn có thể cài đặt. Dán địa chỉ hoặc nhập mã.';

  @override
  String get extAddRepository => 'Thêm kho lưu trữ';

  @override
  String get refreshRepository => 'Làm mới';

  @override
  String extensionSystemOff(String system) {
    return '$system đang tắt';
  }

  @override
  String extFormSubtitle(String version) {
    return 'Phần cài đặt · phiên bản $version';
  }

  @override
  String get extFormProviders => 'Nhà cung cấp';

  @override
  String get extFormNoneOn => 'Không có nhà cung cấp nào đang bật';

  @override
  String get extFormAddress => 'Địa chỉ trang web';

  @override
  String get extFormAddressOwn => 'Mặc định của tiện ích';

  @override
  String get extFormAddressOther => 'Địa chỉ khác…';

  @override
  String get extFormNothing => 'Không có gì để tùy chỉnh ở đây.';

  @override
  String get extFormSwitchOn => 'Hãy bật tiện ích để thấy toàn bộ cài đặt.';

  @override
  String get extFormNotRunning => 'Tiện ích hiện không chạy';

  @override
  String get extFormReading => 'Đang đọc các cài đặt…';

  @override
  String extFormMissing(String reason) {
    return 'Có thể còn thiếu một số cài đặt: $reason';
  }

  @override
  String get extFormDiscardTitle => 'Bỏ những thay đổi của bạn?';

  @override
  String get extFormDiscard => 'Bỏ thay đổi';

  @override
  String get extFormKeepEditing => 'Tiếp tục chỉnh sửa';

  @override
  String get extFormNotSaved =>
      'Không thể lưu. Những thay đổi của bạn vẫn còn ở đây. Hãy thử lại.';

  @override
  String get extFormNoRoom =>
      'Không thể lưu: thiết bị này đã hết dung lượng. Những thay đổi của bạn vẫn còn ở đây. Hãy giải phóng dung lượng rồi lưu lại.';

  @override
  String get extFormSaved => 'Đã lưu cài đặt';

  @override
  String extFormProvidersOff(int off, int all) {
    String _temp0 = intl.Intl.pluralLogic(
      off,
      locale: localeName,
      other: '$off/$all nhà cung cấp đang tắt',
    );
    return '$_temp0';
  }

  @override
  String extSwapUnknown(String version, String repoName) {
    return 'Thao tác này sẽ thay bản bạn đang có bằng phiên bản $version từ $repoName, và từ đó chỉ nhận bản cập nhật từ $repoName.';
  }

  @override
  String extSwapKeeps(String repoName) {
    return 'Những gì bạn đã đặt trong tiện ích này, kể cả mật khẩu, vẫn gắn với bản bạn đang có và sẽ trở lại nếu bạn quay về bản đó. Bản mới bắt đầu từ đầu. Chỉ cài đặt nếu bạn tin tưởng $repoName.';
  }

  @override
  String playerGoOnFrom(String time) {
    return 'Tiếp tục từ $time';
  }

  @override
  String playerGoOnFromOtherDevice(String time) {
    return 'Tiếp tục từ $time, nơi bạn dừng lại trên thiết bị khác';
  }

  @override
  String extInstallFrom(String name) {
    return 'Cài đặt từ $name';
  }

  @override
  String get extDetailUpdatesFrom => 'Bản cập nhật từ';

  @override
  String get extDetailAlsoIn => 'Cũng có trong';

  @override
  String extDetailVersionNewer(String version, String newer) {
    return '$version (đã có $newer)';
  }

  @override
  String get extDetailAuthors => 'Tác giả';

  @override
  String get extDetailLanguages => 'Ngôn ngữ';

  @override
  String get extDetailTypes => 'Loại';

  @override
  String get extDetailSize => 'Kích thước';

  @override
  String get extDetailPackage => 'ID gói';

  @override
  String get extDetailUnlisted =>
      'Vẫn hoạt động, nhưng không nhận bản cập nhật nữa';

  @override
  String extDetailUndo(String name) {
    return 'Cài đặt lại từ $name để hoàn tác';
  }

  @override
  String extRemoveBody(String name) {
    return 'Nội dung trong mục Đã lưu từ $name được giữ lại. Những gì bạn đã đặt trong tiện ích này, kể cả mật khẩu, vẫn ở trên thiết bị này cho đến khi bạn xóa các cài đặt đó.';
  }

  @override
  String get extForget => 'Xóa các cài đặt';

  @override
  String extForgetTitle(String name) {
    return 'Xóa các cài đặt của $name?';
  }

  @override
  String get extForgetBody =>
      'Mọi thứ tiện ích này lưu trên thiết bị sẽ bị xóa, kể cả mật khẩu. Nếu bạn cài đặt lại, tiện ích sẽ bắt đầu từ đầu.';

  @override
  String extForgotten(String name) {
    return 'Đã xóa các cài đặt của $name';
  }

  @override
  String extToastInstalled(String name) {
    return 'Đã cài đặt $name';
  }

  @override
  String extToastUpdated(String name) {
    return 'Đã cập nhật $name';
  }

  @override
  String extToastInstallFailed(String name) {
    return 'Không thể cài đặt $name';
  }

  @override
  String extToastUpdateFailed(String name) {
    return 'Không thể cập nhật $name';
  }

  @override
  String extToastRemoveFailed(String name) {
    return 'Không thể gỡ $name';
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
          'Thao tác này sẽ xóa kho lưu trữ và $countString nhà cung cấp được cài đặt từ đó.',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveRepoOnly => 'Thao tác này sẽ xóa kho lưu trữ.';

  @override
  String get extRemoveRepoNothing => 'Không có gì được cài đặt từ đó.';

  @override
  String extRemoveRepoMoves(int count, String name) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$countString nhà cung cấp được giữ lại và nhận bản cập nhật từ $name.',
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
          '$countString nhà cung cấp được giữ lại, nhưng không nhận bản cập nhật nữa.',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveRepoSettings =>
      'Các cài đặt của những tiện ích bị gỡ, kể cả mật khẩu, vẫn ở trên thiết bị này.';

  @override
  String extRemoveRepoUnfollows(String name) {
    return 'Đồng thời bỏ theo dõi $name.';
  }

  @override
  String get extRemoveRepoChanged => 'Trong lúc đó đã có thay đổi.';

  @override
  String extSwapRemoved(String version, String repoName) {
    return 'Thao tác này sẽ cài đặt phiên bản $version từ $repoName, và từ đó chỉ nhận bản cập nhật từ $repoName.';
  }

  @override
  String extSwapLeft(String repoName) {
    return 'Những gì bản đã gỡ để lại trên thiết bị này, kể cả mật khẩu, vẫn là của riêng bản đó, và bản mới không đọc được. Chỉ cài đặt nếu bạn tin tưởng $repoName.';
  }

  @override
  String get debrid => 'Debrid';

  @override
  String get debridAbout =>
      'Phát torrent qua dịch vụ debrid của bạn, dưới dạng liên kết direct.';

  @override
  String get debridNotPremium => 'Không phải tài khoản premium';

  @override
  String debridCodeRefused(String service) {
    return '$service không còn chấp nhận mã này';
  }

  @override
  String get debridCodeUnread => 'Hiện không đọc được mã đã lưu';

  @override
  String get debridStoreUnread => 'Hiện không đọc được bộ nhớ bảo mật';

  @override
  String get debridService => 'Dịch vụ';

  @override
  String get debridCode => 'Mã';

  @override
  String get debridShowCode => 'Hiện mã';

  @override
  String debridCodeFrom(String page) {
    return 'Sao chép mã từ $page.';
  }

  @override
  String debridCodeNeeded(String service) {
    return 'Nhập mã của bạn từ $service.';
  }

  @override
  String debridCodeNeededUnread(String service) {
    return 'Nhập mã của bạn từ $service. Nếu đã có mã được lưu thì hiện không đọc được mã đó.';
  }

  @override
  String get debridCodeSaved => 'Đã lưu mã.';

  @override
  String get debridReplace => 'Thay';

  @override
  String debridCodeWrong(String service) {
    return '$service báo mã này sai. Hãy sao chép lại từ trang tài khoản của bạn.';
  }

  @override
  String debridNoAnswer(String service) {
    return '$service không phản hồi kịp thời.';
  }

  @override
  String get debridOffline => 'Có vẻ bạn đang ngoại tuyến.';

  @override
  String debridTrouble(String service) {
    return '$service hiện đang gặp sự cố.';
  }

  @override
  String debridTooMany(String service) {
    return '$service nhận quá nhiều yêu cầu. Hãy chờ một phút.';
  }

  @override
  String debridBlocked(String service) {
    return '$service từ chối mạng này. Nguyên nhân có thể là VPN hoặc nhà mạng của bạn.';
  }

  @override
  String debridLocked(String service) {
    return '$service đã khóa tài khoản này.';
  }

  @override
  String debridSays(String service, String message) {
    return '$service cho biết: $message';
  }

  @override
  String debridAnswerUnread(String service) {
    return 'SkyStream không đọc được phản hồi của $service. Hãy thử lại sau.';
  }

  @override
  String get debridNotSaved => 'Không thể lưu mã. Ổ đĩa có bị đầy không?';

  @override
  String get debridNotDeleted => 'Không thể xóa mã. Ổ đĩa có bị đầy không?';

  @override
  String get debridCodeUnreadNote =>
      'Hiện không đọc được mã đã lưu. Debrid sẽ tắt cho đến khi đọc được.';

  @override
  String get debridStoreUnreadNote =>
      'Hiện không đọc được bộ nhớ bảo mật. Nếu có mã được lưu trong đó, mã sẽ không hoạt động cho đến khi đọc được.';

  @override
  String get debridDisconnectBody =>
      'Mã đã lưu sẽ bị xóa. Để kết nối lại, bạn cần nhập lại mã.';

  @override
  String get libraryReasonDebridSignIn => 'Hãy đăng nhập dịch vụ debrid';

  @override
  String get libraryReasonDebridAccount =>
      'Tài khoản debrid hiện không nhận thêm được';

  @override
  String get libraryReasonDebridFetch =>
      'Dịch vụ debrid không lấy được nội dung này';

  @override
  String get libraryDebridFetches => 'Dịch vụ debrid đang lấy nội dung này';

  @override
  String get libraryNoticeOpen => 'Mở SkyStream để tiếp tục.';

  @override
  String libraryNoticeCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString mục tải xuống',
    );
    return '$_temp0';
  }

  @override
  String libraryNoticeFinishedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count mục đã tải xuống xong',
    );
    return '$_temp0';
  }

  @override
  String libraryNoticeStoppedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count mục tải xuống đã dừng',
    );
    return '$_temp0';
  }

  @override
  String get libraryNoticeNoMemory => 'Đang chờ thiết bị này có thêm RAM trống';

  @override
  String extInstallAll(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Cài đặt tất cả ($countString)';
  }

  @override
  String get extAllInstalled => 'Đã cài đặt tất cả';

  @override
  String get extStop => 'Dừng';

  @override
  String extInstallingOf(int at, int total) {
    final intl.NumberFormat atNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String atString = atNumberFormat.format(at);
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return 'Đang cài đặt $atString/$totalString…';
  }

  @override
  String extCountFailed(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString thất bại';
  }

  @override
  String get extInstallStopped => 'Đã dừng';

  @override
  String extCountElsewhere(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString đến từ kho lưu trữ khác',
    );
    return '$_temp0';
  }

  @override
  String extInstalledFrom(String name) {
    return 'Đã cài đặt từ $name';
  }

  @override
  String get extStopFollowing => 'Bỏ theo dõi';

  @override
  String extStopFollowingAsk(String name) {
    return 'Bỏ theo dõi $name?';
  }

  @override
  String get extStopFollowingBody =>
      'Các kho lưu trữ đến từ bộ sưu tập này được giữ lại, cùng với tiện ích trong đó. Kho lưu trữ mới của bộ sưu tập sẽ không được thêm nữa.';

  @override
  String get extCollectionBrought => 'Đã thêm các kho lưu trữ này';

  @override
  String extCollectionMissing(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Còn $count kho lưu trữ khác trong danh sách không có ở đây.',
    );
    return '$_temp0';
  }

  @override
  String get extCollectionBroughtNone =>
      'Không có kho lưu trữ nào của bộ sưu tập này ở đây.';

  @override
  String get extAddHelp => 'Dán địa chỉ hoặc nhập mã.';

  @override
  String get extAddField => 'Địa chỉ hoặc mã của kho lưu trữ';

  @override
  String get extAddPaste => 'Dán';

  @override
  String get extAddNothingToPaste => 'Không có văn bản nào để dán';

  @override
  String get extAddAdd => 'Thêm';

  @override
  String get extAddAdding => 'Đang thêm…';

  @override
  String extAddReading(int done, int total) {
    return '$done/$total kho lưu trữ…';
  }

  @override
  String extAddOpenPage(String page) {
    return 'Mở $page';
  }

  @override
  String extAddAdded(String name, String what) {
    return 'Đã thêm $name · $what';
  }

  @override
  String extAddAddedNamed(String name) {
    return 'Đã thêm $name';
  }

  @override
  String extAddFollowed(int count, String name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Đã thêm $count kho lưu trữ từ $name',
    );
    return '$_temp0';
  }

  @override
  String extAddFollowedSome(int count, int total, String name) {
    return 'Đã thêm $count/$total kho lưu trữ từ $name';
  }

  @override
  String extAddAlready(String name) {
    return 'Đã được thêm trước đó · $name';
  }

  @override
  String get extSettingsNeedsAttention => 'Cài đặt, cần chú ý';

  @override
  String extNewsUpdatedOne(String name) {
    return 'Đã cập nhật $name';
  }

  @override
  String extNewsUpdatedTwo(String first, String second) {
    return 'Đã cập nhật $first và $second';
  }

  @override
  String extNewsUpdated(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Đã cập nhật $count nhà cung cấp',
    );
    return '$_temp0';
  }

  @override
  String extNewsFreshOne(String name) {
    return 'Nhà cung cấp mới: $name';
  }

  @override
  String extNewsFreshTwo(String first, String second) {
    return 'Nhà cung cấp mới: $first và $second';
  }

  @override
  String extNewsFresh(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count nhà cung cấp mới',
    );
    return '$_temp0';
  }

  @override
  String extNewsUpdatedExtensions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Đã cập nhật $count tiện ích',
    );
    return '$_temp0';
  }

  @override
  String extNewsFreshOneExtension(String name) {
    return 'Tiện ích mới: $name';
  }

  @override
  String extNewsFreshTwoExtensions(String first, String second) {
    return 'Tiện ích mới: $first và $second';
  }

  @override
  String extNewsFreshExtensions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tiện ích mới',
    );
    return '$_temp0';
  }

  @override
  String extSwapMayKeep(String repoName) {
    return 'Không rõ các cài đặt của tiện ích này dành cho kho lưu trữ nào, nên bản mới có thể đọc được, kể cả mật khẩu. Chỉ cài đặt nếu bạn tin tưởng $repoName.';
  }

  @override
  String extSwapGets(String repoName) {
    return 'Những gì bạn đã đặt trong tiện ích này, kể cả mật khẩu, là dành cho bản từ $repoName, nên bản mới sẽ nhận được. Chỉ cài đặt nếu bạn tin tưởng $repoName.';
  }

  @override
  String extSwapKeepsFor(String source, String repoName) {
    return 'Những gì bạn đã đặt trong tiện ích này, kể cả mật khẩu, được giữ cho bản từ $source. Bản mới không đọc được. Chỉ cài đặt nếu bạn tin tưởng $repoName.';
  }

  @override
  String extSwapGoesBack(String repoName) {
    return 'Những gì bạn đã đặt trong tiện ích này, kể cả mật khẩu, vẫn gắn với bản bạn đang có. Bản mới nhận lại những gì bạn đã đặt khi dùng bản từ $repoName. Chỉ cài đặt nếu bạn tin tưởng $repoName.';
  }

  @override
  String extKeptFrom(String source) {
    return 'Các cài đặt của bản từ $source vẫn được giữ. Bản này không đọc được các cài đặt đó.';
  }

  @override
  String get extKeptOld =>
      'Các cài đặt trước đây vẫn được giữ, nhưng không rõ dành cho kho lưu trữ nào. Bản này không đọc được các cài đặt đó.';

  @override
  String get extKeptUse => 'Dùng ở đây';

  @override
  String extKeptUseFrom(String source) {
    return 'Dùng các cài đặt từ $source';
  }

  @override
  String get extKeptUseOld => 'Dùng các cài đặt cũ';

  @override
  String extKeptTitle(String name) {
    return 'Dùng các cài đặt này của $name ở đây?';
  }

  @override
  String extKeptBody(String name, String source, String repoName) {
    return 'Khi đó, bản này của $name đọc được những gì bạn đã đặt cho $source, kể cả mật khẩu, còn những gì bạn đã đặt trong bản này sẽ bị xóa. Chỉ làm vậy nếu bạn tin tưởng $repoName.';
  }

  @override
  String extKeptBodyOld(String name, String repoName) {
    return 'Không rõ các cài đặt này dành cho kho lưu trữ nào. Nếu bạn dùng, bản này của $name sẽ đọc được các cài đặt đó, kể cả mật khẩu, còn những gì bạn đã đặt trong bản này sẽ bị xóa. Chỉ làm vậy nếu bạn tin tưởng $repoName.';
  }

  @override
  String extKeptUsed(String name) {
    return '$name hiện đang dùng các cài đặt đó';
  }

  @override
  String get titleChannelDetails => 'Chi tiết kênh';

  @override
  String playerQualityLowered(String quality, String better) {
    return 'Đang phát ở $quality. $better quá nặng đối với thiết bị này.';
  }

  @override
  String get titleDownloadByDebrid =>
      'Dịch vụ debrid của bạn sẽ lấy nội dung này';

  @override
  String get titleDownloadAllByDebrid =>
      'Dịch vụ debrid của bạn sẽ lấy các tập này';

  @override
  String titleDebridRefused(String service) {
    return '$service từ chối mã';
  }

  @override
  String titleDebridRefusedWay(
    String settings,
    String accounts,
    String debrid,
  ) {
    return 'Nhập lại mã trong $settings › $accounts › $debrid.';
  }

  @override
  String extRowMoved(String name) {
    return 'Bản cập nhật giờ đến từ $name';
  }

  @override
  String get extAboutProvider => 'Giới thiệu nhà cung cấp này';

  @override
  String extHubPaused(String system) {
    return 'Tạm dừng cập nhật khi $system đang tắt';
  }

  @override
  String get extNuvioSwitch => 'Scraper Nuvio';

  @override
  String get extNuvioOn =>
      'Tìm nguồn cho phim điện ảnh và phim bộ, bên cạnh các tiện ích khác của bạn.';

  @override
  String get extNuvioOff =>
      'Đang tắt: không tìm nguồn trong các scraper. Không có gì bị xóa.';

  @override
  String get extLeftForgetOne => 'Xóa các cài đặt';

  @override
  String get extLeftForget => 'Xóa các cài đặt';

  @override
  String extLeftBehind(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString nhà cung cấp để lại cài đặt',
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
      other: '$countString mục để lại cài đặt',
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
      other: 'Xóa các cài đặt của $countString nhà cung cấp?',
    );
    return '$_temp0';
  }

  @override
  String get extLeftBody =>
      'Mật khẩu cũng bị xóa. Thao tác này không thể hoàn tác.';

  @override
  String extLeftForgotten(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Đã xóa các cài đặt của $countString nhà cung cấp',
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
      other: 'Không thể xóa các cài đặt của $countString nhà cung cấp',
    );
    return '$_temp0';
  }

  @override
  String get extLeftNone => 'Không còn cài đặt nào để xóa';

  @override
  String extHubUpdatingExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Đang cập nhật $countString tiện ích…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineExtensions => 'Ngoại tuyến · tiện ích vẫn chạy';

  @override
  String get extHubAutomaticExtensions => 'Tự động cập nhật';

  @override
  String extCountExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString tiện ích',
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
      other: 'Tìm trong $countString tiện ích',
      zero: 'Tìm tiện ích',
    );
    return '$_temp0';
  }

  @override
  String extNoMatchExtensions(String query) {
    return 'Không có tiện ích nào khớp với “$query”';
  }

  @override
  String get extNothingInstalledExtensions =>
      'Chưa cài đặt gì. Mở một kho lưu trữ bên dưới để cài đặt tiện ích.';

  @override
  String get extFirstRunExtensionsTitle => 'Thêm kho lưu trữ để có tiện ích';

  @override
  String get extFirstRunExtensionsBody =>
      'Kho lưu trữ liệt kê các tiện ích bạn có thể cài đặt. Dán địa chỉ hoặc nhập mã.';

  @override
  String extRemoveRepoGoesExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Thao tác này sẽ xóa kho lưu trữ và $countString tiện ích được cài đặt từ đó.',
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
          '$countString tiện ích được giữ lại, nhưng không nhận bản cập nhật nữa.',
    );
    return '$_temp0';
  }

  @override
  String get extAboutExtension => 'Giới thiệu tiện ích này';

  @override
  String get extAboutScraper => 'Giới thiệu scraper này';

  @override
  String extRemoveBodyBookmarks(String name) {
    return 'Nội dung trong mục Đã lưu từ $name được giữ lại.';
  }

  @override
  String get extAddHelpLink =>
      'Dán địa chỉ hoặc liên kết cloudstreamrepo://, hoặc nhập mã.';

  @override
  String get extAddsRepositories => 'Dùng để thêm kho lưu trữ';

  @override
  String extNamesAndMore(String names, int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$names và $countString mục khác';
  }

  @override
  String extRowNewerPaused(String version, String system) {
    return 'Phiên bản $version đã sẵn sàng. Sẽ được cài đặt khi bật $system.';
  }

  @override
  String extAddedBy(String name) {
    return 'Được thêm bởi $name';
  }

  @override
  String extOpenSite(String host) {
    return 'Mở $host';
  }

  @override
  String extSupportCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Hỗ trợ ($countString)';
  }

  @override
  String get extWindowOpening => 'Đang mở phần cài đặt…';

  @override
  String get extWindowOpeningMessages => 'Đang mở tin nhắn…';

  @override
  String get extWindowNone => 'Không còn cửa sổ cài đặt';

  @override
  String get extWindowNoMessages => 'Không còn tin nhắn nào';

  @override
  String get extWindowNotOpened => 'Không thể mở cửa sổ của tiện ích';

  @override
  String get extWindowApplying => 'Đang áp dụng cài đặt…';

  @override
  String get extWindowApplied => 'Đã áp dụng cài đặt';

  @override
  String get extWindowNotApplied => 'Đã lưu, nhưng hiện không tải được';

  @override
  String get extWindowStopped => 'Cửa sổ của tiện ích đã ngừng hoạt động';

  @override
  String extWhy(String what, String why) {
    return '$what: $why';
  }

  @override
  String get libraryOnlyOneHere =>
      'Thiết bị này có ít RAM nên chỉ dùng 1 mục, 1 kết nối';

  @override
  String get extFormPassword => 'Đã lưu mật khẩu';

  @override
  String get extFormPasswordShut =>
      'Đã lưu mật khẩu, nhưng hiện không đọc được';

  @override
  String get extFormPasswordLost => 'Không còn đọc được mật khẩu đã lưu';

  @override
  String get extFormPasswordReplace => 'Thay';

  @override
  String get extFormPasswordRemove => 'Xóa';

  @override
  String get extFormPasswordGoes => 'Sẽ bị xóa khi bạn lưu';

  @override
  String get extFormPasswordEmpty => 'Để trống để giữ mật khẩu đã lưu.';

  @override
  String get extFormNoNumber => 'Đây không phải là số';

  @override
  String get extFormNotChosen => 'Chưa chọn';

  @override
  String get extFormDefaults => 'Dùng giá trị mặc định';

  @override
  String get extFormShut =>
      'Hiện không đọc được mật khẩu đã lưu vì bộ nhớ bảo mật của thiết bị này không phản hồi. Scraper này sẽ không chạy cho đến khi đọc được.';

  @override
  String get extFormLost =>
      'Thiết bị này không còn đọc được một số cài đặt đã lưu. Scraper này sẽ không chạy cho đến khi bạn nhập lại các cài đặt đó và lưu.';

  @override
  String get extFormKeyShut =>
      'Không thể lưu: bộ nhớ bảo mật của thiết bị này không phản hồi. Những thay đổi của bạn vẫn còn ở đây. Hãy thử lại, hoặc chọn “Vẫn lưu”: khi đó, bạn phải nhập lại mọi mật khẩu khác đã lưu cho các scraper.';

  @override
  String get extFormUnread =>
      'Hiện không đọc được các cài đặt đã lưu. Các cài đặt đó vẫn được giữ.';

  @override
  String extFormNoFields(String reason) {
    return '$reason. Các cài đặt đã lưu vẫn được giữ.';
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
    );
    return '$_temp0';
  }

  @override
  String extCountOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString đang bật';
  }

  @override
  String extCountGone(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString đã bị gỡ';
  }

  @override
  String get extNotCheckedNow => 'chưa kiểm tra được';

  @override
  String extSearchHintScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Tìm trong $countString scraper',
      zero: 'Tìm scraper',
    );
    return '$_temp0';
  }

  @override
  String extNoMatchScrapers(String query) {
    return 'Không có scraper nào khớp với “$query”';
  }

  @override
  String get extNothingOn =>
      'Chưa bật scraper nào. Mở một kho lưu trữ bên dưới để bật.';

  @override
  String get extFirstRunScrapersTitle => 'Thêm kho lưu trữ để có scraper';

  @override
  String get extFirstRunScrapersBody =>
      'Kho lưu trữ liệt kê các scraper bạn có thể bật. Dán địa chỉ của một kho.';

  @override
  String extHubUpdatingScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Đang cập nhật $countString scraper…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineScrapers => 'Ngoại tuyến · scraper không đổi';

  @override
  String get extHubAutomaticScrapers => 'Tự động cập nhật';

  @override
  String get extTest => 'Chạy thử';

  @override
  String get extTesting => 'Đang chạy thử…';

  @override
  String extTestSources(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString nguồn',
    );
    return '$_temp0';
  }

  @override
  String extTestHeight(String height) {
    return 'tối đa ${height}p';
  }

  @override
  String get extTestNone => 'Không có nguồn cho phim chạy thử';

  @override
  String get extTestNoneWhy =>
      'Có thể chỉ là scraper của một trang web nhỏ hoặc theo khu vực không có phim đó';

  @override
  String get extTestFailed => 'Chạy thử thất bại';

  @override
  String extTestFailedWhy(String reason) {
    return 'Chạy thử thất bại: $reason';
  }

  @override
  String get extPasswordMissing => 'Thiếu mật khẩu';

  @override
  String get extPasswordMissingWhy =>
      'Thiết bị này không đọc được mật khẩu đã lưu. Hãy nhập lại trong phần cài đặt của scraper.';

  @override
  String extLeftOut(String name) {
    return 'Không thể chạy cùng $name';
  }

  @override
  String get extLeftOutWhy =>
      'Chỉ có thể bật một trong hai. Để dùng scraper này, hãy tắt scraper kia';

  @override
  String get extBadgeOffByDefault => 'Mặc định tắt';

  @override
  String get extBadgeLimited => 'Hạn chế';

  @override
  String get extBadgeNotHere => 'Thiết bị không hỗ trợ';

  @override
  String get extMarkOffByDefault =>
      'Tác giả đặt mặc định là tắt cho đến khi bạn bật';

  @override
  String get extMarkLimited => 'Tác giả cho biết scraper này tìm được ít nguồn';

  @override
  String get extMarkNotHere =>
      'Tác giả tạo scraper này cho loại thiết bị khác nên không thể bật ở đây';

  @override
  String get extDetailFormats => 'Định dạng';

  @override
  String get extTurnAllOn => 'Bật tất cả';

  @override
  String get extTurnAllOff => 'Tắt tất cả';

  @override
  String extTurnedOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Đã bật $countString scraper',
      zero: 'Tất cả đã bật từ trước',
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
      other: 'Đã tắt $countString scraper',
      zero: 'Tất cả đã tắt từ trước',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveScrapers =>
      'Scraper của kho này sẽ bị gỡ khỏi thiết bị, cùng với cài đặt và mật khẩu. Những cài đặt mà scraper của kho lưu trữ khác cũng dùng sẽ được giữ lại.';

  @override
  String extRemoveScrapersOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString scraper của kho này đang bật.',
      zero: 'Không có scraper nào của kho này đang bật.',
    );
    return '$_temp0';
  }

  @override
  String get extAddHelpAddress =>
      'Dán địa chỉ manifest của một kho lưu trữ Nuvio.';

  @override
  String get extAddFieldAddress => 'Địa chỉ kho lưu trữ';

  @override
  String get libraryFolderLost =>
      'Sẽ được lưu trong thư mục riêng của SkyStream. Ứng dụng không còn dùng được thư mục tải xuống trước đây của bạn.';

  @override
  String migrationPartFailed(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'Không thể chuyển cài đặt của bạn.',
      'secrets': 'Không thể chuyển thông tin đăng nhập của bạn.',
      'history': 'Không thể chuyển lịch sử xem của bạn.',
      'library': 'Không thể chuyển mục Đã lưu của bạn.',
      'downloads': 'Không thể chuyển nội dung tải xuống của bạn.',
      'extensionData': 'Không thể chuyển dữ liệu mà các tiện ích đã lưu.',
      'extensions': 'Không thể chuyển các tiện ích của bạn.',
      'other': 'Không thể chuyển một phần thư viện của bạn.',
    });
    return '$_temp0';
  }

  @override
  String get migrationPartHint =>
      'Hãy thử lại hoặc bỏ qua phần này. Phần này vẫn ở trên thiết bị.';

  @override
  String migrationStoppedAt(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'Quá trình đã dừng ở phần cài đặt của bạn.',
      'secrets': 'Quá trình đã dừng ở thông tin đăng nhập của bạn.',
      'history': 'Quá trình đã dừng ở lịch sử xem của bạn.',
      'library': 'Quá trình đã dừng ở mục Đã lưu của bạn.',
      'downloads': 'Quá trình đã dừng ở nội dung tải xuống của bạn.',
      'extensionData': 'Quá trình đã dừng ở dữ liệu mà các tiện ích đã lưu.',
      'extensions': 'Quá trình đã dừng ở các tiện ích của bạn.',
      'other': 'Quá trình đã dừng ở một phần thư viện của bạn.',
    });
    return '$_temp0 Hãy thử lại hoặc bỏ qua phần này. Phần này vẫn ở trên thiết bị.';
  }

  @override
  String get migrationStoppedAgain =>
      'Hãy thử lại hoặc bỏ qua tất cả phần còn lại. Dữ liệu đó vẫn ở trên thiết bị này.';

  @override
  String get migrationNoRoom => 'Thiết bị này không còn dung lượng trống.';

  @override
  String get migrationNoRoomHint =>
      'Hãy giải phóng dung lượng rồi thử lại. Hoặc mở SkyStream ngay: ứng dụng sẽ thử lại vào lần khởi động sau.';

  @override
  String get migrationNoRoomOnly => 'Hãy giải phóng dung lượng rồi thử lại.';

  @override
  String get migrationNotRead =>
      'Việc cập nhật thư viện của bạn chưa hoàn tất.';

  @override
  String get migrationNotReadHint =>
      'Hãy thử lại. Hoặc mở SkyStream ngay: ứng dụng sẽ thử lại vào lần khởi động sau.';

  @override
  String get migrationTryAgain => 'Thử lại';

  @override
  String get migrationContinue => 'Bỏ qua phần này';

  @override
  String get migrationContinueRest => 'Bỏ qua tất cả';

  @override
  String get migrationNotNow => 'Để sau';

  @override
  String get importNewsTitle =>
      'Một số dữ liệu chưa được chuyển từ phiên bản cũ';

  @override
  String importNewsPart(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'Cài đặt',
      'secrets': 'Thông tin đăng nhập',
      'history': 'Lịch sử xem',
      'library': 'Mục Đã lưu',
      'downloads': 'Nội dung tải xuống',
      'extensionData': 'Dữ liệu mà các tiện ích đã lưu',
      'extensions': 'Tiện ích',
      'other': 'Một phần thư viện của bạn',
    });
    return '$_temp0';
  }

  @override
  String importNewsStays(String settings, String app) {
    return 'Dữ liệu của phiên bản cũ vẫn ở trên thiết bị này. Hãy thử lại ngay, hoặc để sau trong $settings › $app.';
  }

  @override
  String importNewsExtensions(int count, String settings) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Cần cài đặt lại $count tiện ích',
    );
    return '$_temp0: mở $settings.';
  }

  @override
  String importNewsSignIns(String settings, String accounts) {
    return 'Nếu trước đây bạn đã đăng nhập dịch vụ đồng bộ lịch sử xem, hãy đăng nhập lại trong $settings › $accounts.';
  }

  @override
  String get homeNoPageBody =>
      'Tiện ích của bạn không có nội dung cho Trang chủ. Hãy tìm nội dung trong Khám phá hoặc bằng Tìm kiếm.';

  @override
  String get extAddonsTitle => 'Add-on của bạn';

  @override
  String get extAddonsOrder =>
      'Tìm trong các add-on theo thứ tự này. Thông tin chi tiết của nội dung đến từ add-on đầu tiên có thông tin đó.';

  @override
  String get extAddonsNone =>
      'Chưa có add-on nào. Thêm một add-on bằng địa chỉ, hoặc chọn bên dưới.';

  @override
  String get extAddonLink => 'Liên kết add-on';

  @override
  String get extAddonHelp =>
      'Dán địa chỉ hoặc liên kết stremio:// của add-on. Nếu đã thiết lập add-on trên trang web của add-on đó, hãy sao chép liên kết ở nút Install.';

  @override
  String get extAddonCatalogs => 'Danh mục';

  @override
  String extAddonAnswered(String when) {
    return 'Đã phản hồi ($when)';
  }

  @override
  String extAddonNoAnswer(String when, String reason) {
    return 'Không phản hồi ($when): $reason';
  }

  @override
  String get extAddonNeedsSetup => 'Chưa thiết lập';

  @override
  String get extAddonOffHelps =>
      'Đang tắt. Vẫn cung cấp chi tiết và tìm kiếm cho các add-on khác.';

  @override
  String get extAddonSetUp => 'Thiết lập';

  @override
  String extAddonSetUpNamed(String name) {
    return 'Thiết lập $name';
  }

  @override
  String extAddonSetUpElsewhere(String host) {
    return 'Thiết lập trên điện thoại hoặc máy tính tại $host, rồi thêm liên kết bạn nhận được.';
  }

  @override
  String get extAddonConfigure => 'Cấu hình trên web';

  @override
  String get extAddonAgain => 'Thêm lại';

  @override
  String extAddonAgainNamed(String name) {
    return 'Thêm lại $name';
  }

  @override
  String extAddonPriority(int place, int count) {
    return 'Ưu tiên $place trên $count';
  }

  @override
  String get extAddonMoveUp => 'Chuyển lên';

  @override
  String get extAddonMoveDown => 'Chuyển xuống';

  @override
  String get extAddonCheck => 'Kiểm tra add-on này';

  @override
  String get extAddonHelps => 'Hỗ trợ add-on khác';

  @override
  String get extAddonHelpsLine =>
      'Cung cấp chi tiết và tìm kiếm khi các add-on khác không có. Nếu tắt, một số nội dung sẽ không mở được.';

  @override
  String get extAddonRemoveBody =>
      'Danh mục và nguồn của add-on này sẽ không còn. Nội dung trong mục Đã lưu từ add-on này được giữ lại, và vẫn mở được nếu một add-on khác có.';

  @override
  String get extAddonRemoveHelps =>
      'Add-on này vẫn cung cấp chi tiết và tìm kiếm cho các add-on khác.';

  @override
  String extAddonReplaced(String name) {
    return 'Đã cập nhật $name. Thiết lập mới đã thay cho thiết lập cũ.';
  }

  @override
  String get extAddonServer => 'Máy chủ';

  @override
  String get extAddonGives => 'Cung cấp';

  @override
  String get extAddonAbout => 'Giới thiệu add-on này';

  @override
  String extAddonSearchHint(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Tìm trong $count add-on',
      zero: 'Tìm add-on',
    );
    return '$_temp0';
  }

  @override
  String extAddonNoMatch(String query) {
    return 'Không có add-on nào khớp với “$query”';
  }

  @override
  String get extAboutCinemeta =>
      'Danh sách phim điện ảnh và phim bộ của chính Stremio, kèm thông tin chi tiết';

  @override
  String get extAboutOpenSubtitles => 'Phụ đề bằng nhiều ngôn ngữ';

  @override
  String get extDiscoverTitle => 'Tìm thêm add-on';

  @override
  String extDiscoverFailed(String reason) {
    return 'Không thể tải danh sách của Stremio: $reason';
  }

  @override
  String get extDiscoverEmpty => 'Danh sách của Stremio hiện đang trống.';

  @override
  String get extDiscoverOffline =>
      'Bạn đang ngoại tuyến. Hãy thử lại khi có kết nối.';

  @override
  String get extDiscoverUnread =>
      'Không đọc được danh sách của Stremio. Hãy thử lại sau.';

  @override
  String extHubCheckingAddons(int done, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: 'Đang kiểm tra $done/$total add-on…',
      one: 'Đang kiểm tra $total add-on…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineAddons => 'Ngoại tuyến · cần có kết nối';

  @override
  String extHubNotCheckedAddons(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Không thể kiểm tra $count add-on',
    );
    return '$_temp0';
  }

  @override
  String get extHubAutomaticAddons => 'Tự động cập nhật';

  @override
  String get extUpdateWebView => 'Cập nhật WebView';

  @override
  String get libraryAllDownloads => 'Tất cả nội dung tải xuống';

  @override
  String extHomeShows(String name) {
    return 'Trang chủ giờ hiển thị $name';
  }

  @override
  String get extAddonOnExplore => 'Danh mục của add-on này có trong Khám phá';

  @override
  String get extensionPageAsks => 'Một trang web';

  @override
  String get extListInstalled => 'Tất cả mục đã cài đặt';

  @override
  String get extReposInUse => 'Đang dùng';

  @override
  String get extReposMore => 'Kho lưu trữ khác';

  @override
  String extSearchRepositories(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Tìm trong $countString kho lưu trữ',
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

    return 'Đã cài đặt $countString/$totalString';
  }

  @override
  String extOnOfTotal(int count, int total) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return 'Đang bật $countString/$totalString';
  }

  @override
  String playerSubtitleKeyRefused(
    String service,
    String settings,
    String accounts,
  ) {
    return '$service không chấp nhận mã API của bạn. Nhập lại trong $settings › $accounts.';
  }

  @override
  String playerSubtitleSignInRefused(
    String service,
    String settings,
    String accounts,
  ) {
    return '$service không chấp nhận tên hoặc mật khẩu của bạn. Nhập lại trong $settings › $accounts.';
  }

  @override
  String get extReposFollowed => 'Danh sách đang theo dõi';

  @override
  String playerQualityLoweredSlow(String quality, String better) {
    return 'Đang phát ở $quality. Kết nối quá chậm để phát $better.';
  }

  @override
  String playerSourceChangedSlow(String source, String before) {
    return 'Đang phát từ $source. $before tải quá chậm.';
  }

  @override
  String playerTooSlowOffer(String options, String tab) {
    return 'Nguồn này tải quá chậm. Lựa chọn khác: $options › $tab';
  }

  @override
  String playOnDevice(String name) {
    return 'Phát trên $name';
  }

  @override
  String playOnSent(String name) {
    return 'Đã gửi đến $name';
  }

  @override
  String playOnNotReached(String name) {
    return '$name không phản hồi. Hãy mở SkyStream trên thiết bị đó; cả hai phải dùng chung một mạng Wi-Fi.';
  }

  @override
  String playOnRefused(String name) {
    return '$name không mở được nội dung này.';
  }

  @override
  String get phoneRemote => 'Điều khiển bằng điện thoại';

  @override
  String get phoneRemoteLineHere =>
      'Dùng điện thoại để điều khiển SkyStream trên thiết bị này';

  @override
  String get phoneRemoteLinePhone =>
      'Điều khiển SkyStream trên TV hoặc máy tính của bạn';

  @override
  String get remoteAllow => 'Cho phép điện thoại điều khiển SkyStream';

  @override
  String get remoteAllowLine => 'Qua mạng gia đình, không cần Internet';

  @override
  String get remoteStepNetwork =>
      'Kết nối điện thoại với cùng một mạng gia đình.';

  @override
  String remoteStepOpen(String settings, String page) {
    return 'Trên điện thoại, mở SkyStream rồi vào $settings › $page.';
  }

  @override
  String remoteStepChoose(String name) {
    return 'Chọn $name ở đó và nhập mã này:';
  }

  @override
  String get remoteScan => 'Hoặc quét mã QR này bằng camera của điện thoại.';

  @override
  String get remoteQrCode => 'Mã QR để kết nối điện thoại';

  @override
  String remoteAddressHere(String address) {
    return 'Điện thoại không tìm thấy thiết bị này? Hãy nhập địa chỉ này trên điện thoại: $address';
  }

  @override
  String get remoteCodeSpent => 'Mã sai đã được nhập quá nhiều lần.';

  @override
  String get remotePhones => 'Điện thoại';

  @override
  String get remotePhoneUnnamed => 'Điện thoại chưa có tên';

  @override
  String get remoteForgetPhone =>
      'Điện thoại đó sẽ không điều khiển được SkyStream trên thiết bị này cho đến khi bạn kết nối lại.';

  @override
  String get remoteForgetDevice =>
      'Điện thoại này sẽ không điều khiển được thiết bị đó cho đến khi bạn kết nối lại.';

  @override
  String get remoteNotSeen =>
      'Điện thoại không thể tự tìm thấy thiết bị này. Hãy nhập địa chỉ của thiết bị này trên điện thoại.';

  @override
  String get remoteNotAllowed =>
      'SkyStream chưa được phép tìm thiết bị trên mạng của bạn. Hãy cho phép trong phần cài đặt của thiết bị này, ở mục “Mạng cục bộ”.';

  @override
  String get remoteNotOpened =>
      'Không thể bật tính năng điều khiển bằng điện thoại.';

  @override
  String get remoteNoNetwork => 'Thiết bị này chưa kết nối với mạng gia đình.';

  @override
  String get remoteWindows =>
      'Không điện thoại nào kết nối được? Hãy đặt mạng này thành “Riêng tư” trong Windows. Nếu vẫn chưa được, quản trị viên phải cho phép SkyStream trong tường lửa.';

  @override
  String get remoteYourDevices => 'Thiết bị của bạn';

  @override
  String get remoteNearby => 'Trên mạng này';

  @override
  String get remoteLooking => 'Đang tìm TV và máy tính…';

  @override
  String remoteHowTo(String settings, String page) {
    return 'Trên TV hoặc máy tính, mở SkyStream, vào $settings › $page rồi bật tính năng này. Cả hai phải dùng chung một mạng Wi-Fi. Không dùng được trên các mạng tách riêng từng thiết bị, chẳng hạn ở khách sạn.';
  }

  @override
  String get remoteTypeAddress => 'Nhập địa chỉ';

  @override
  String get remoteTypeAddressLine =>
      'Địa chỉ nằm trên TV hoặc máy tính, ngay dưới mã';

  @override
  String get remoteAddress => 'Địa chỉ';

  @override
  String get remoteAddressWrong =>
      'Đây không phải là địa chỉ trên mạng gia đình';

  @override
  String get remoteNobodyThere => 'SkyStream không phản hồi ở địa chỉ này';

  @override
  String remoteCodeHelp(String name) {
    return 'Nhập 6 chữ số hiển thị trên $name.';
  }

  @override
  String get remoteConnect => 'Kết nối';

  @override
  String remoteInvite(String name) {
    return 'Kết nối điện thoại này với $name?';
  }

  @override
  String get remoteInviteBody =>
      'Sau đó, điện thoại này có thể điều khiển SkyStream trên thiết bị đó.';

  @override
  String remoteInviteKnown(String name) {
    return '$name đã được kết nối. Chỉ kết nối lại nếu bạn vừa quét mã trên màn hình của thiết bị đó.';
  }

  @override
  String get remoteWrongCode => 'Mã không đúng. Hãy xem màn hình và nhập lại.';

  @override
  String remoteShowsNone(String name, String settings, String page) {
    return '$name hiện không hiển thị mã. Hãy mở $settings › $page trên thiết bị đó.';
  }

  @override
  String remoteBusy(String name) {
    return '$name đang bận kết nối với điện thoại khác. Hãy thử lại sau giây lát.';
  }

  @override
  String remoteForgotten(String name) {
    return '$name không còn nhận ra điện thoại này. Hãy kết nối lại.';
  }

  @override
  String remoteVersions(String name) {
    return 'Hãy cập nhật SkyStream trên điện thoại này và trên $name.';
  }

  @override
  String remoteConnecting(String name) {
    return 'Đang kết nối với $name…';
  }

  @override
  String remotePlayingOn(String name) {
    return 'Đang phát trên $name';
  }

  @override
  String remoteTitleLooking(String title) {
    return 'Đang tìm “$title”…';
  }

  @override
  String remoteTitleMissing(String title) {
    return 'Không tiện ích nào của bạn có “$title”.';
  }

  @override
  String get remoteButtons => 'Nút bấm';

  @override
  String get remoteKeyboard => 'Bàn phím';

  @override
  String remoteTypeOn(String name) {
    return 'Nhập trên $name';
  }

  @override
  String get remoteTypeHidden =>
      'Nội dung đã nhập trước đó không hiển thị ở đây.';

  @override
  String get remoteUp => 'Lên';

  @override
  String get remoteDown => 'Xuống';

  @override
  String get profiles => 'Hồ sơ';

  @override
  String get profilesLine => 'Mỗi người có lịch sử và mục Đã lưu riêng';

  @override
  String get profilesNote =>
      'Mỗi hồ sơ có lịch sử, mục Đã lưu và tài khoản đồng bộ lịch sử xem riêng.';

  @override
  String get profilesSwitch =>
      'Để chuyển hồ sơ, hãy nhấn vào ảnh hồ sơ ở đầu Trang chủ.';

  @override
  String get profileSwitch => 'Chuyển hồ sơ';

  @override
  String get profileWho => 'Ai đang xem?';

  @override
  String get profileAdd => 'Thêm hồ sơ';

  @override
  String get profilesEdit => 'Chỉnh sửa hồ sơ';

  @override
  String get profileEdit => 'Chỉnh sửa hồ sơ';

  @override
  String get profileFirst => 'Hồ sơ 1';

  @override
  String profileLocked(String name) {
    return '$name, yêu cầu mã PIN';
  }

  @override
  String get profileName => 'Tên';

  @override
  String get profileNameNeeded => 'Hãy nhập tên';

  @override
  String profileNameLong(int count) {
    return 'Tối đa $count ký tự';
  }

  @override
  String profilesFull(int count) {
    return 'Thiết bị này chỉ có chỗ cho $count hồ sơ';
  }

  @override
  String get profilePin => 'Mã PIN';

  @override
  String get profilePinAsked => 'Cần nhập khi mở hồ sơ này';

  @override
  String get profilePinChange => 'Đổi mã PIN';

  @override
  String profilePinOf(String name) {
    return 'Mã PIN của hồ sơ $name';
  }

  @override
  String get profilePinChoose => 'Chọn mã PIN';

  @override
  String get profilePinAgain => 'Nhập lại mã PIN';

  @override
  String get profilePinDiffers => 'Hai mã PIN không khớp. Hãy chọn lại.';

  @override
  String get profilePinNote => '4 chữ số';

  @override
  String profilePinWrong(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Mã PIN sai. Còn $count lần thử',
    );
    return '$_temp0';
  }

  @override
  String profilePinWait(String time) {
    return 'Nhập sai mã PIN quá nhiều lần. Hãy thử lại sau $time';
  }

  @override
  String profilePinDigits(int count, int all) {
    return 'Đã nhập $count trên $all chữ số';
  }

  @override
  String get profilePinDelete => 'Xóa chữ số cuối';

  @override
  String get profilePinForgot => 'Quên mã PIN?';

  @override
  String profileForgetTitle(String name) {
    return 'Xóa hồ sơ “$name” khỏi thiết bị này?';
  }

  @override
  String profileEmptyTitle(String name) {
    return 'Làm trống hồ sơ “$name” trên thiết bị này?';
  }

  @override
  String get profileForgetBody =>
      'Không thể xem lại hay bỏ qua mã PIN đã quên. Thao tác này sẽ xóa lịch sử, mục Đã lưu, dấu đã xem và thông tin đăng nhập dịch vụ đồng bộ lịch sử xem của hồ sơ này trên thiết bị này.';

  @override
  String get profileForget => 'Xóa khỏi thiết bị';

  @override
  String get profileEmpty => 'Làm trống';

  @override
  String get profileDelete => 'Xóa hồ sơ';

  @override
  String profileDeleteTitle(String name) {
    return 'Xóa hồ sơ “$name”?';
  }

  @override
  String get profilesResetOthers =>
      'Các hồ sơ khác trên thiết bị này cũng bị xóa, cùng mọi thứ trong đó.';

  @override
  String get profileDeleteBody =>
      'Thao tác này sẽ xóa lịch sử, mục Đã lưu, dấu đã xem và thông tin đăng nhập dịch vụ đồng bộ lịch sử xem của hồ sơ này, cả trên các thiết bị khác của bạn nếu có đồng bộ.';

  @override
  String get profileKeptApart => 'Riêng cho từng hồ sơ';

  @override
  String get profileOwnHistory => 'Lịch sử, mục Đã lưu, dấu đã xem';

  @override
  String get profileOwnHistoryNote => 'Mỗi hồ sơ có phần của riêng mình';

  @override
  String get profileOwnTrackers => 'Tài khoản đồng bộ lịch sử xem';

  @override
  String get profileShared =>
      'Tiện ích, nội dung tải xuống và các cài đặt của ứng dụng được dùng chung cho mọi người trên thiết bị này.';

  @override
  String get profilePinIsALock =>
      'Mã PIN ngăn người khác mở hồ sơ, nhưng không mã hóa dữ liệu nào.';

  @override
  String get profileFaceSmile => 'Mỉm cười';

  @override
  String get profileFaceLaugh => 'Cười lớn';

  @override
  String get profileFaceShades => 'Đeo kính râm';

  @override
  String get profileFaceSurprise => 'Ngạc nhiên';

  @override
  String get profileFaceSquint => 'Cười tít mắt';

  @override
  String get profileFaceWink => 'Nháy mắt';

  @override
  String get profileFaceSleep => 'Đang ngủ';

  @override
  String get profileFaceTongue => 'Lè lưỡi';

  @override
  String get backupAndSync => 'Sao lưu & đồng bộ';

  @override
  String get backupAndSyncLine =>
      'Lưu dữ liệu của bạn vào tệp hoặc phục hồi từ tệp';

  @override
  String get backupAndSyncLineBoth =>
      'Dữ liệu của bạn trên mọi thiết bị hoặc trong một tệp';

  @override
  String get backup => 'Bản sao lưu';

  @override
  String get backupSave => 'Lưu bản sao lưu';

  @override
  String get backupSaveLine =>
      'Lịch sử, mục Đã lưu, tiện ích và các cài đặt trong một tệp';

  @override
  String get backupRestoreFrom => 'Phục hồi từ tệp';

  @override
  String get backupRestoreFromLine =>
      'Bạn sẽ thấy nội dung của tệp trước khi phục hồi';

  @override
  String get backupUndo => 'Hoàn tác lần phục hồi gần nhất';

  @override
  String get backupUndoLine => 'Có thể hoàn tác cho đến khi SkyStream đóng';

  @override
  String get backupProtect => 'Bảo vệ bằng mật khẩu';

  @override
  String get backupOpenNote =>
      'Bất kỳ ai có tệp này đều đọc được. Vì vậy, thông tin đăng nhập, mã API, địa chỉ add-on và dữ liệu do tiện ích lưu sẽ không có trong tệp.';

  @override
  String get backupSealedNote =>
      'Mọi thứ đều được lưu vào tệp, kể cả thông tin đăng nhập của bạn. Không có mật khẩu thì không ai mở được tệp. Không có cách nào đặt lại mật khẩu.';

  @override
  String get backupPasswordAgain => 'Nhập lại mật khẩu';

  @override
  String backupPasswordShort(int count) {
    return 'Ít nhất $count ký tự';
  }

  @override
  String get backupPasswordDiffers => 'Hai mật khẩu không khớp';

  @override
  String get backupNobody => 'Hãy chọn ít nhất một hồ sơ';

  @override
  String get backupSaveShort =>
      'Không đọc được một số thông tin đăng nhập hoặc mã API nên tệp thiếu phần này.';

  @override
  String get backupSaved => 'Đã lưu bản sao lưu';

  @override
  String get backupSaveFailed => 'Không thể lưu bản sao lưu';

  @override
  String backupNoneFound(String folder) {
    return 'SkyStream không thấy bản sao lưu nào trong $folder';
  }

  @override
  String get backupOtherFile => 'Chọn tệp khác';

  @override
  String get backupNoWindow => 'Thiết bị này không có cửa sổ để chọn tệp.';

  @override
  String get backupNotOne => 'Tệp này không phải là bản sao lưu của SkyStream.';

  @override
  String get backupNewer =>
      'Bản sao lưu này được tạo bằng phiên bản SkyStream mới hơn. Hãy cập nhật ứng dụng trước.';

  @override
  String get backupDamaged => 'Bản sao lưu này bị hỏng hoặc không đầy đủ.';

  @override
  String get backupTooLarge => 'Dung lượng quá lớn đối với một bản sao lưu.';

  @override
  String get backupOpenHelp =>
      'Bản sao lưu này được bảo vệ. Hãy nhập mật khẩu đã dùng khi lưu.';

  @override
  String get backupOpen => 'Mở bản sao lưu';

  @override
  String get backupWrongPassword =>
      'Đó không phải là mật khẩu của bản sao lưu này';

  @override
  String get backupRestore => 'Phục hồi';

  @override
  String backupFrom(String system, String date) {
    return 'Bản sao lưu SkyStream từ $system, $date';
  }

  @override
  String backupFromDate(String date) {
    return 'Bản sao lưu SkyStream, $date';
  }

  @override
  String get backupTrust =>
      'Chỉ phục hồi bản sao lưu do bạn tạo hoặc bạn tin tưởng.';

  @override
  String get backupHistory => 'Lịch sử và dấu đã xem';

  @override
  String backupTitles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count nội dung',
    );
    return '$_temp0';
  }

  @override
  String backupEpisodes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tập',
    );
    return '$_temp0';
  }

  @override
  String backupRepositories(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count kho lưu trữ',
    );
    return '$_temp0';
  }

  @override
  String get backupSettingsHold => 'Trình phát, phụ đề, mạng và các mục khác';

  @override
  String get backupAccountsHold => 'Thông tin đăng nhập, mật khẩu và mã API';

  @override
  String get backupAccountsNone => 'Chỉ có trong bản sao lưu có mật khẩu';

  @override
  String get backupNone => 'Không có trong bản sao lưu này';

  @override
  String get backupHere => 'Những gì đang có trên thiết bị này';

  @override
  String get backupKeep => 'Giữ và thêm';

  @override
  String get backupKeepNote =>
      'Mọi thứ ở đây được giữ lại. Mục nào có ở cả hai nơi thì lấy bản mới hơn.';

  @override
  String get backupReplace => 'Thay thế';

  @override
  String get backupNotWhole =>
      'Một phần của tệp này bị thiếu hoặc không đọc được. Vì vậy, chỉ có thể thêm vào những gì đang có ở đây, và không có gì bị thay thế.';

  @override
  String get backupReplaceNote =>
      'Những phần bạn chọn sẽ giống hệt như trong bản sao lưu. Trong các phần đó, những gì bản sao lưu không có sẽ bị xóa khỏi thiết bị này.';

  @override
  String get backupReplaceTitle => 'Thay thế những gì đang có ở đây?';

  @override
  String get backupCanUndo => 'Bạn có thể hoàn tác cho đến khi SkyStream đóng.';

  @override
  String get backupRestored => 'Đã phục hồi bản sao lưu';

  @override
  String backupAdded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Đã thêm $count mục',
    );
    return '$_temp0';
  }

  @override
  String backupChanged(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Đã thay đổi $count mục',
    );
    return '$_temp0';
  }

  @override
  String backupRemoved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Đã xóa $count mục',
    );
    return '$_temp0';
  }

  @override
  String get backupNothingNew => 'Mọi thứ đều đã có sẵn ở đây.';

  @override
  String backupUnread(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Không đọc được $count mục.',
    );
    return '$_temp0';
  }

  @override
  String backupAddonsByHand(String names) {
    return 'Hãy tự thêm lại các kho lưu trữ và add-on này, vì địa chỉ của chúng không có trong tệp: $names';
  }

  @override
  String get backupStartsAnew =>
      'SkyStream sẽ khởi động lại ngay để áp dụng thông tin đăng nhập.';

  @override
  String get backupRestoreFailed =>
      'Chưa phục hồi được mọi thứ. Hãy thử lại hoặc hoàn tác trong Sao lưu & đồng bộ.';

  @override
  String get backupUndoTitle => 'Hoàn tác lần phục hồi gần nhất?';

  @override
  String get backupUndoBody =>
      'Những gì bản sao lưu đã thêm hoặc thay đổi sẽ trở về như trước. Những gì bạn thay đổi từ đó đến nay được giữ lại. Các tiện ích đã được cài đặt cũng được giữ lại.';

  @override
  String get backupUndoKeepsAccounts =>
      'Thông tin đăng nhập của bạn vẫn giữ như hiện tại, vì không đọc được hết trước khi phục hồi.';

  @override
  String get backupUndone => 'Đã hoàn tác lần phục hồi';

  @override
  String get collections => 'Bộ sưu tập';

  @override
  String get collectionsAllBookmarks => 'Tất cả nội dung đã lưu';

  @override
  String get collectionNew => 'Bộ sưu tập mới';

  @override
  String get collectionAdd => 'Thêm vào bộ sưu tập';

  @override
  String collectionTitles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count nội dung',
      zero: 'Chưa có nội dung nào',
    );
    return '$_temp0';
  }

  @override
  String get collectionName => 'Tên';

  @override
  String collectionNameFault(int count) {
    return 'Hãy đặt tên có tối đa $count ký tự.';
  }

  @override
  String get collectionRename => 'Đổi tên';

  @override
  String get collectionChangeOrder => 'Đổi thứ tự';

  @override
  String get collectionOrderByRemote =>
      'Nhấn OK để chọn một nội dung, di chuyển bằng các nút mũi tên, rồi nhấn OK lần nữa.';

  @override
  String get fieldPressOk => 'Nhấn OK để nhập';

  @override
  String get collectionOrderByHand =>
      'Kéo các nội dung để sắp xếp theo thứ tự bạn muốn.';

  @override
  String collectionPlace(int number, int count) {
    return '$number/$count';
  }

  @override
  String collectionDeleteAsk(String name) {
    return 'Xóa bộ sưu tập “$name”?';
  }

  @override
  String get collectionDeleteKeeps => 'Các nội dung trong đó vẫn ở mục Đã lưu.';

  @override
  String get collectionTakeOut => 'Xóa khỏi bộ sưu tập này';

  @override
  String collectionAdded(String name) {
    return 'Đã thêm vào “$name”';
  }

  @override
  String collectionTakenOut(String name) {
    return 'Đã xóa khỏi “$name”';
  }

  @override
  String get collectionEmpty =>
      'Để thêm nội dung, hãy chọn “Thêm vào bộ sưu tập” trong menu của nội dung đó.';

  @override
  String get sync => 'Đồng bộ';

  @override
  String get syncLine =>
      'Lịch sử, mục Đã lưu, dấu đã xem, tiện ích và các cài đặt. Dữ liệu được mã hóa trước khi rời khỏi thiết bị này.';

  @override
  String get syncLater =>
      'Hiện không thể kết nối với máy chủ. Ứng dụng sẽ tự thử lại.';

  @override
  String get syncWaiting =>
      'Đã kết nối. Hãy mở SkyStream trên cả thiết bị kia của bạn để dữ liệu ở đó được chuyển sang đây.';

  @override
  String get syncGone =>
      'Đồng bộ đã kết thúc: trên một thiết bị khác, hoặc vì thiết bị này đã lâu không được dùng. Những gì có trên thiết bị này vẫn được giữ lại. Để tiếp tục, hãy bật lại đồng bộ hoặc nhập mã.';

  @override
  String get syncTooOld =>
      'Một thiết bị khác có SkyStream mới hơn. Hãy cập nhật SkyStream trên thiết bị này để tiếp tục đồng bộ.';

  @override
  String get syncStuck =>
      'Không thể tiếp tục đồng bộ: trình quản lý mật khẩu của thiết bị này đang bị khóa, hoặc thiết bị đã hết dung lượng lưu trữ. Ứng dụng sẽ tự thử lại.';

  @override
  String get syncHeld =>
      'Đồng bộ đang tạm dừng vì trước đó SkyStream đã không khởi động đúng cách. Hãy đóng ứng dụng, mở lại rồi thử lần nữa.';

  @override
  String get syncNotKept =>
      'Thiết bị này không lưu được khóa mã hóa dùng để đồng bộ. Trình quản lý mật khẩu của thiết bị có thể đang bị khóa: hãy mở khóa hoặc khởi động lại thiết bị, rồi thử lại.';

  @override
  String get syncKeyUnprotected =>
      'Bộ nhớ bảo mật của thiết bị này không nhận khóa mã hóa mà SkyStream dùng để đồng bộ, nên khóa đó được giữ trong tệp cài đặt của ứng dụng. Ai đọc được tệp đó, như các chương trình khác trên máy Mac, có thể xem và thay đổi những gì các thiết bị của bạn dùng chung.';

  @override
  String get syncYourDevices => 'Thiết bị của bạn';

  @override
  String syncSynced(String when) {
    return 'Đồng bộ $when';
  }

  @override
  String get syncThisDevice => 'Thiết bị này';

  @override
  String get syncPhone => 'Điện thoại';

  @override
  String get syncTablet => 'Máy tính bảng';

  @override
  String get syncTv => 'TV';

  @override
  String get syncComputer => 'Máy tính';

  @override
  String get syncAdd => 'Thêm thiết bị';

  @override
  String get syncAddLine => 'Hiện mã để quét hoặc nhập';

  @override
  String get syncPicture => 'Mã QR, bên cạnh có mã để nhập';

  @override
  String get syncScan => 'Quét mã QR này bằng thiết bị kia';

  @override
  String syncOrType(String settings, String page, String enter) {
    return 'Hoặc trên thiết bị đó, vào $settings › $page › $enter rồi nhập mã này:';
  }

  @override
  String get syncOnce => 'Dùng được một lần, trong 10 phút tới';

  @override
  String get syncRanOut => 'Mã này đã hết hạn.';

  @override
  String syncCame(String name) {
    return '$name đã được kết nối';
  }

  @override
  String get syncEnter => 'Nhập mã';

  @override
  String get syncEnterLine => 'Từ thiết bị có dữ liệu của bạn';

  @override
  String syncEnterHelp(String settings, String page, String add) {
    return 'Trên thiết bị có dữ liệu của bạn, vào $settings › $page › $add. Sau đó nhập vào đây mã mà thiết bị đó hiển thị.';
  }

  @override
  String get syncConnecting => 'Đang kết nối… Có thể mất vài giây.';

  @override
  String get syncCodeShort => 'Mã gồm 12 ký tự, có cả chữ cái và chữ số';

  @override
  String get syncCodeWrong =>
      'Mã này không dùng được hoặc không còn hiệu lực. Mỗi mã chỉ dùng được một lần, trong 10 phút: hãy hiện mã mới trên thiết bị kia.';

  @override
  String get syncTooMany =>
      'Đã có quá nhiều lần thử từ mạng của bạn. Hãy chờ 1 giờ rồi thử lại.';

  @override
  String get syncTooManyToday =>
      'Hôm nay đã có quá nhiều lần thử từ mạng của bạn. Hãy thử lại vào ngày mai.';

  @override
  String get syncFull =>
      'Máy chủ hiện không còn chỗ cho thiết bị mới. Hãy thử lại vào hôm khác.';

  @override
  String get syncUnreachable =>
      'Không thể kết nối với máy chủ. Hãy kiểm tra kết nối hoặc thử lại sau. Chưa có gì bị thay đổi.';

  @override
  String get syncAskTitle =>
      'Chia sẻ dữ liệu với các thiết bị liên kết với mã này?';

  @override
  String get syncAskShared =>
      'Từ bây giờ, thiết bị này và các thiết bị liên kết với mã này sẽ dùng chung lịch sử, mục Đã lưu, dấu đã xem, hồ sơ, tiện ích và các cài đặt.';

  @override
  String get syncAskHistories =>
      'Lịch sử trên thiết bị này và lịch sử trên các thiết bị đó sẽ được gộp lại và không thể tách ra nữa.';

  @override
  String syncAskProfile(String name) {
    return 'Hồ sơ “$name” sẽ được gộp làm một với hồ sơ đầu tiên trên các thiết bị đó. Lịch sử của hai hồ sơ sẽ được gộp lại và không thể tách ra nữa.';
  }

  @override
  String get syncAskStays =>
      'Thông tin đăng nhập, mã API, mật khẩu và nội dung tải xuống chỉ ở lại trên thiết bị này.';

  @override
  String get syncAskOwn =>
      'Chỉ tiếp tục nếu mã này hiển thị trên một thiết bị của chính bạn và thiết bị đó đang ở trước mặt bạn. Nếu mã này do người khác gửi cho bạn, họ sẽ thấy những gì bạn xem và có thể thay đổi những nội dung đó, còn tiện ích của họ sẽ được đưa vào thiết bị này.';

  @override
  String get syncConnect => 'Kết nối';

  @override
  String get syncJoined =>
      'Đã kết nối. Dữ liệu trên các thiết bị khác của bạn sẽ được chuyển sang đây trong nền.';

  @override
  String get syncAlready => 'Thiết bị này đã được đồng bộ';

  @override
  String syncAlreadyLine(String sync) {
    return 'Để kết nối thiết bị này với các thiết bị khác, trước tiên hãy tắt “$sync” ở đây.';
  }

  @override
  String get syncOffTitle => 'Tắt đồng bộ?';

  @override
  String get syncOffLine =>
      'Những gì có trên thiết bị này vẫn ở lại đây, và các thiết bị khác tiếp tục đồng bộ mà không có thiết bị này. Hoặc kết thúc đồng bộ trên mọi thiết bị: khi đó, những gì máy chủ đang giữ sẽ bị xóa.';

  @override
  String get syncOffHere => 'Chỉ ở đây';

  @override
  String get syncOffAll => 'Trên mọi thiết bị';

  @override
  String get syncAddons => 'Cần tự thêm';

  @override
  String syncAddonsBody(String page, String names) {
    return 'Địa chỉ của chúng có thể chứa khóa cá nhân nên chúng không được đồng bộ. Hãy thêm chúng trong $page: $names';
  }

  @override
  String get backupOthersToo =>
      'Các thiết bị khác của bạn đang đồng bộ với thiết bị này cũng sẽ thay đổi theo.';

  @override
  String backupSyncIsEasier(String sync) {
    return 'Để đưa dữ liệu của bạn sang thiết bị khác, “$sync” dễ hơn: không cần tệp.';
  }

  @override
  String get settingsResetEndsSync =>
      'Đồng bộ sẽ kết thúc trên thiết bị này. Các thiết bị khác của bạn vẫn giữ nguyên những gì đang có.';

  @override
  String get backupUndoConfirm => 'Hoàn tác phục hồi';

  @override
  String get discordStatus => 'Trạng thái Discord';

  @override
  String get discordStatusLine => 'Bạn bè trên Discord sẽ thấy bạn đang xem gì';

  @override
  String get forYou => 'Dành cho bạn';

  @override
  String get forYouLine =>
      'Một mục trên Trang chủ, dựa trên những gì bạn xem và lưu';

  @override
  String get notInterested => 'Không quan tâm';

  @override
  String accountPageHelpOpen(String service) {
    return 'Mở trang của $service và cho phép SkyStream ở đó.';
  }

  @override
  String get accountPageHelpTv =>
      'Quét mã QR bằng điện thoại, hoặc mở địa chỉ trên bất kỳ thiết bị nào. Sau đó cho phép SkyStream ở đó.';

  @override
  String accountPageNoBrowser(String address) {
    return 'Không mở được trình duyệt. Hãy mở $address trên bất kỳ thiết bị nào.';
  }

  @override
  String get accountTmdbKeeps =>
      'Danh sách xem và đánh giá của bạn vẫn được giữ trên TMDB.';

  @override
  String get tmdbWatchlist => 'Danh sách xem TMDB';

  @override
  String get tmdbWatchlistAdd => 'Thêm vào danh sách xem TMDB';

  @override
  String get tmdbWatchlistRemove => 'Xóa khỏi danh sách xem TMDB';

  @override
  String get tmdbWatchlistEmpty =>
      'Để thêm nội dung, hãy chọn “Thêm vào danh sách xem TMDB” trong menu của nội dung đó.';

  @override
  String get tmdbRate => 'Đánh giá trên TMDB';

  @override
  String get tmdbRatingRemove => 'Xóa đánh giá';

  @override
  String get tmdbRatingRemoved => 'Đã xóa đánh giá';

  @override
  String tmdbStars(int count) {
    return '$count trên 10 sao';
  }

  @override
  String get debridServiceNames => 'Real-Debrid, AllDebrid, TorBox';

  @override
  String get importNewsDone => 'Giờ mọi thứ đã có ở đây';

  @override
  String get importNewsNotThisTime => 'Lần này vẫn không được';

  @override
  String get importNewsStartsAnew =>
      'SkyStream sẽ khởi động lại ngay để hiển thị những gì đã chuyển sang.';

  @override
  String get titleOfflineSaved =>
      'Ngoại tuyến · đang hiện nội dung đã tải xuống';

  @override
  String get server => 'Máy chủ';

  @override
  String get serverLineOurs =>
      'Đồng bộ và các buổi xem chung chạy qua máy chủ của SkyStream';

  @override
  String serverLineOwn(String server) {
    return 'Đồng bộ và các buổi xem chung chạy qua $server';
  }

  @override
  String get serverLineNone =>
      'Dành cho đồng bộ và các buổi xem chung: máy chủ của riêng bạn';

  @override
  String get serverHelp =>
      'SkyStream mã hóa mọi thứ trước khi rời khỏi thiết bị này. Nếu không muốn dùng máy chủ của SkyStream, bạn có thể đưa máy chủ của riêng mình lên mạng miễn phí.';

  @override
  String get serverGuide => 'Cách thiết lập';

  @override
  String get serverUse => 'Dùng máy chủ này';

  @override
  String get serverUseOurs => 'Dùng máy chủ của SkyStream';

  @override
  String get serverWantsHttps =>
      'Ngoài mạng gia đình của bạn, địa chỉ phải bắt đầu bằng https://.';

  @override
  String get serverNotReached =>
      'Máy chủ không phản hồi. Hãy kiểm tra địa chỉ và kết nối của bạn.';

  @override
  String get serverOther =>
      'Có thứ gì đó ở địa chỉ này, nhưng không phải máy chủ dành cho SkyStream.';

  @override
  String get serverUnready =>
      'Máy chủ này chưa được thiết lập đầy đủ hoặc đã quá cũ. Hãy chạy lại phần cài đặt của nó trên máy tính.';

  @override
  String get serverMoveTitle =>
      'Rời khỏi nhóm đồng bộ hiện tại của thiết bị này?';

  @override
  String get serverMoveBody =>
      'Thiết bị này bắt đầu đồng bộ mới qua máy chủ kia. Những gì có trên thiết bị vẫn ở lại. Các thiết bị khác của bạn tiếp tục đồng bộ với nhau mà không có thiết bị này. Sau đó, hãy thêm chúng vào nhóm đồng bộ mới.';

  @override
  String syncAskServer(String server) {
    return 'Các thiết bị kia đồng bộ qua máy chủ $server, không phải máy chủ của SkyStream. Khi đó thiết bị này cũng sẽ dùng máy chủ ấy, kể cả cho các buổi xem chung.';
  }

  @override
  String get syncAskServerOurs =>
      'Các thiết bị kia đồng bộ qua máy chủ của SkyStream. Khi đó thiết bị này sẽ dùng lại máy chủ ấy, kể cả cho các buổi xem chung.';

  @override
  String syncOtherServer(String server) {
    return 'Nếu thiết bị kia của bạn dùng máy chủ khác, trước tiên hãy chọn cùng máy chủ đó ở đây, trong mục “$server”.';
  }

  @override
  String syncAddServer(String row, String server) {
    return 'Nếu bạn nhập mã bằng tay, trước tiên hãy nhập máy chủ này trên thiết bị đó, trong mục “$row”: $server';
  }

  @override
  String partyAskTitle(String server) {
    return 'Kết nối với $server?';
  }

  @override
  String get partyAskBody =>
      'Buổi xem chung này không nằm trên máy chủ của SkyStream mà trên máy chủ do một người tự vận hành. Người vận hành thấy địa chỉ internet của bạn và thời điểm bạn tham gia, nhưng không thấy tên phim, tên người hay tin nhắn. Chỉ tiếp tục nếu bạn biết ai đã mời mình.';

  @override
  String partyOn(String server) {
    return 'Buổi xem chung này nằm trên máy chủ $server.';
  }

  @override
  String get partyInviteLine =>
      'Hãy gửi lời mời cho những người khác hoặc để họ quét hình ảnh. Chỉ có mã thì chưa đủ.';

  @override
  String get partyInviteCopy => 'Sao chép lời mời';

  @override
  String partyInvitationLink(String title, String link) {
    return 'Cùng xem “$title” với mình trên SkyStream nhé. Mở liên kết này, hoặc mở Cài đặt trong SkyStream, chọn “Tham gia bằng mã” rồi dán liên kết vào đó: $link';
  }

  @override
  String get partyPasteInvitation =>
      'Nếu buổi xem chung nằm trên máy chủ riêng, hãy dán toàn bộ lời mời vào đây.';

  @override
  String get partyTryOurs => 'Tìm trên máy chủ của SkyStream';

  @override
  String get titleDownloadOnMobileData => 'Bạn đang dùng dữ liệu di động.';
}
