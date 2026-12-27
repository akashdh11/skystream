// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Korean (`ko`).
class AppLocalizationsKo extends AppLocalizations {
  AppLocalizationsKo([String locale = 'ko']) : super(locale);

  @override
  String get appTitle => 'SkyStream';

  @override
  String get languageName => '한국어';

  @override
  String get home => '홈';

  @override
  String get search => '검색';

  @override
  String get explore => '탐색';

  @override
  String get exploreAnime => '애니메이션 탐색';

  @override
  String get library => '라이브러리';

  @override
  String get settings => '설정';

  @override
  String get extensions => '확장 프로그램';

  @override
  String get retry => '재시도';

  @override
  String get factoryReset => '전체 초기화';

  @override
  String get startupError => '시작 오류';

  @override
  String get general => '일반';

  @override
  String get recordWatchHistory => '시청 기록 남기기';

  @override
  String get fullScreenMode => '전체 화면';

  @override
  String get defaultHomeScreen => '기본 홈 화면';

  @override
  String get player => '플레이어';

  @override
  String get defaultPlayer => '기본 플레이어';

  @override
  String get leftGesture => '왼쪽 제스처';

  @override
  String get rightGesture => '오른쪽 제스처';

  @override
  String get doubleTapToSeek => '더블 탭하여 탐색';

  @override
  String get swipeToSeek => '스와이프하여 탐색';

  @override
  String get seekDuration => '탐색 시간';

  @override
  String get defaultResizeMode => '기본 화면 크기 모드';

  @override
  String get hardwareDecoding => '하드웨어 디코딩';

  @override
  String get network => '네트워크';

  @override
  String get dnsOverHttps => '보안 DNS(DoH)';

  @override
  String get dohProvider => 'DoH 제공자';

  @override
  String get githubProxy => 'GitHub 프록시';

  @override
  String get githubProxySubtitle =>
      'ISP 차단을 우회하도록 확장 프로그램 다운로드를 jsDelivr로 우회합니다.';

  @override
  String get manageExtensions => '확장 프로그램 관리';

  @override
  String get resetDataKeepExtensions => '데이터 초기화 (확장 프로그램 유지)';

  @override
  String get developer => '개발자';

  @override
  String get developerOptions => '개발자 옵션';

  @override
  String get about => '정보';

  @override
  String get version => '버전';

  @override
  String get openSourceLicences => '오픈소스 라이선스';

  @override
  String get openSourceLicencesSubtitle =>
      'SkyStream은 GNU GPL v3에 따라 배포되는 자유 소프트웨어입니다';

  @override
  String get appLegalese =>
      'Copyright © 2025–2026 SkyStream 기여자.\nSkyStream은 자유 소프트웨어입니다. GNU 일반 공중 사용 허가서(GNU General Public License) 버전 3의 조건에 따라 재배포하고 수정할 수 있습니다. 어떠한 보증도 제공하지 않습니다(ABSOLUTELY NO WARRANTY). 소스 코드: github.com/akashdh11/skystream.';

  @override
  String get enabled => '활성화됨';

  @override
  String get disabled => '비활성화됨';

  @override
  String get discord => 'Discord';

  @override
  String get discordSubtitle => '우리 서버에 참여하세요';

  @override
  String get telegram => 'Telegram';

  @override
  String get telegramSubtitle => '우리 채널에 참여하세요';

  @override
  String developedBy(String name) {
    return '$name 개발';
  }

  @override
  String get system => '시스템 설정';

  @override
  String get dark => '다크 모드';

  @override
  String get light => '라이트 모드';

  @override
  String get later => '나중에';

  @override
  String get updateNow => '지금 업데이트';

  @override
  String get save => '저장';

  @override
  String get cancel => '취소';

  @override
  String get close => '닫기';

  @override
  String get delete => '삭제';

  @override
  String get viewDetails => '상세 보기';

  @override
  String get clearAll => '모두 지우기';

  @override
  String get all => '전체';

  @override
  String get none => '없음';

  @override
  String get confirmDownload => '다운로드 확인';

  @override
  String get downloadNow => '지금 다운로드';

  @override
  String get downloadUnavailable => '이용 불가';

  @override
  String get selectAnotherSource => '다른 소스 선택';

  @override
  String get watchHistoryCleared => '시청 기록이 삭제되었습니다';

  @override
  String get downloadingUpdate => '업데이트 다운로드 중…';

  @override
  String updateAvailableTag(String tag) {
    return '업데이트 가능: $tag';
  }

  @override
  String get selectProviderToStart => '시작하려면 제공자를 선택하세요';

  @override
  String get continueWatching => '계속 시청하기';

  @override
  String get noInternetConnection => '인터넷 연결 없음';

  @override
  String get goToDownloads => '다운로드로 이동';

  @override
  String get selectProvider => '제공자 선택';

  @override
  String get searchHint => '영화, 드라마 검색…';

  @override
  String get recentSearches => '최근 검색어';

  @override
  String removeFromSearchHistory(String query) {
    return '검색 기록에서 \"$query\" 삭제';
  }

  @override
  String get noResultsFound => '결과를 찾을 수 없습니다.';

  @override
  String get popularMovies => '인기 영화';

  @override
  String get popularTVShows => '인기 드라마';

  @override
  String get newMovies => '최신 영화';

  @override
  String get newTVShows => '최신 드라마';

  @override
  String get featuredMovies => '추천 영화';

  @override
  String get featuredTVShows => '추천 드라마';

  @override
  String get downloads => '다운로드';

  @override
  String get bookmarks => '즐겨찾기';

  @override
  String get noDownloadsYet => '다운로드한 콘텐츠가 없습니다';

  @override
  String get deleteAll => '모두 삭제';

  @override
  String get completed => '완료됨';

  @override
  String get statusFinished => '완료';

  @override
  String get statusFailed => '실패';

  @override
  String get statusCanceled => '취소됨';

  @override
  String get statusPaused => '일시 중지됨';

  @override
  String get language => '언어';

  @override
  String get english => '영어';

  @override
  String get hindi => '힌디어';

  @override
  String get kannada => '칸나다어';

  @override
  String get unknown => '알 수 없음';

  @override
  String get on => '켜짐';

  @override
  String get off => '꺼짐';

  @override
  String get resetDataSubtitle => '설정, 즐겨찾기, 시청 기록을 지웁니다 (확장 프로그램 유지)';

  @override
  String get factoryResetSubtitle => '모든 데이터, 설정, 확장 프로그램을 삭제합니다';

  @override
  String get developerOptionsSubtitle => '디버그 도구 및 로컬 재생';

  @override
  String get loading => '로딩 중…';

  @override
  String get sec => '초';

  @override
  String get min => '분';

  @override
  String playerRewindSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count초 뒤로',
    );
    return '$_temp0';
  }

  @override
  String playerForwardSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count초 앞으로',
    );
    return '$_temp0';
  }

  @override
  String get builtInPlayer => '내장 플레이어';

  @override
  String get customNotSet => '사용자 정의 (설정되지 않음)';

  @override
  String get left => '왼쪽';

  @override
  String get right => '오른쪽';

  @override
  String size(int size) {
    return '크기: $size';
  }

  @override
  String get background => '배경';

  @override
  String get customDohUrlLabel => '사용자 정의 DoH URL';

  @override
  String get enterCustomDohUrl => '자체 DoH URL을 입력하세요';

  @override
  String get resetDataDialogTitle => '데이터 초기화?';

  @override
  String get resetDataDialogContent =>
      '설정, 즐겨찾기, 시청 기록이 모두 지워집니다. 설치된 확장 프로그램은 삭제되지 않습니다.';

  @override
  String get factoryResetDialogTitle => '전체 초기화?';

  @override
  String get factoryResetDialogContent =>
      '즐겨찾기, 시청 기록, 설정, 확장 프로그램까지 모두 삭제됩니다. 이 작업은 되돌릴 수 없습니다.';

  @override
  String get synopsis => '시놉시스';

  @override
  String get noDescription => '설명이 없습니다.';

  @override
  String get videoAlreadyDownloadedPrompt => '이 영상은 이미 다운로드되었습니다. 어떻게 하시겠습니까?';

  @override
  String get playNow => '지금 재생하기';

  @override
  String get upNext => '다음 화';

  @override
  String get no => '아니요';

  @override
  String get downloadPaused => '다운로드 일시 중지됨';

  @override
  String get downloading => '다운로드 중';

  @override
  String get speed => '속도';

  @override
  String get remaining => '남음';

  @override
  String get resume => '재개';

  @override
  String get pause => '일시 중지';

  @override
  String get subtitles => '자막';

  @override
  String get options => '옵션';

  @override
  String get noSubtitlesFound => '자막을 찾을 수 없습니다';

  @override
  String get playbackSpeed => '재생 속도';

  @override
  String get resetDelay => '지연 초기화';

  @override
  String get resetToDefault => '기본값으로 복원';

  @override
  String get fontSize => '글자 크기';

  @override
  String get textColor => '글자 색상';

  @override
  String get backgroundColor => '배경 색상';

  @override
  String get searchSubtitleNameHint => '자막 이름…';

  @override
  String removeRepoConfirm(String repoName) {
    return '$repoName 저장소를 제거하시겠습니까?';
  }

  @override
  String get addRepository => '저장소 추가';

  @override
  String get installed => '설치됨';

  @override
  String get repositories => '저장소';

  @override
  String get install => '설치';

  @override
  String installFromThisRepositoryTitle(String pluginName) {
    return '이 저장소의 $pluginName 확장 프로그램을 설치하시겠습니까?';
  }

  @override
  String installFromThisRepositoryMessage(
    String source,
    String version,
    String repoName,
  ) {
    return '현재 확장 프로그램은 $source에서 설치한 것입니다. 이 확장 프로그램 대신 $repoName 저장소의 $version 버전을 설치하며, 이후 업데이트는 $repoName 저장소에서만 받습니다.';
  }

  @override
  String get error => '오류';

  @override
  String get ok => '확인';

  @override
  String get movies => '영화';

  @override
  String get series => '드라마/시리즈';

  @override
  String get anime => '애니메이션';

  @override
  String get liveStreams => '실시간 TV';

  @override
  String get debug => '디버그';

  @override
  String get startOver => '처음부터 다시 시작';

  @override
  String get goBack => '뒤로 가기';

  @override
  String get restartApp => '앱 다시 시작';

  @override
  String get resolving => '해석 중…';

  @override
  String get downloaded => '다운로드됨';

  @override
  String get download => '다운로드';

  @override
  String get streamUrl => '스트림 URL';

  @override
  String get play => '재생';

  @override
  String pausedAt(String time) {
    return '$time에서 일시 중지됨';
  }

  @override
  String get confirmClearHistory => '모든 시청 기록을 삭제하시겠습니까?';

  @override
  String seasonWithNumber(Object number) {
    return '시즌 $number';
  }

  @override
  String get starting => '시작 중…';

  @override
  String percentWatched(int percent) {
    return '$percent% 시청함';
  }

  @override
  String get sub => '자막';

  @override
  String get dub => '더빙';

  @override
  String playEpisode(String label, Object season, Object episode) {
    return '$label S$season E$episode';
  }

  @override
  String playEpisodeOnly(String label, int episode) {
    return '$label E$episode';
  }

  @override
  String get debugTools => '디버그 도구';

  @override
  String get playLocalVideo => '로컬 비디오 재생';

  @override
  String get playLocalVideoSubtitle => '기기 내 파일 재생';

  @override
  String get streamUrlSubtitle => 'URL 입력하여 재생';

  @override
  String get streamTorrent => '토렌트 스트리밍';

  @override
  String get streamTorrentSubtitle => '토렌트 파일을 선택하여 재생';

  @override
  String get enterVideoUrlHint => '비디오 주소 입력 (http, magnet 등)';

  @override
  String get networkStream => '네트워크 스트림';

  @override
  String removedFromHistory(String title) {
    return '기록에서 \"$title\" 삭제됨';
  }

  @override
  String get custom => '사용자 정의';

  @override
  String get removeFromHistory => '기록에서 삭제';

  @override
  String get live => '실시간';

  @override
  String get volume => '음량';

  @override
  String get decrease => '낮추기';

  @override
  String get increase => '높이기';

  @override
  String get brightness => '밝기';

  @override
  String get fit => '맞추기';

  @override
  String get zoom => '확대';

  @override
  String get stretch => '늘리기';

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
    return '$playerName의 소스 선택';
  }

  @override
  String get goToExtensions => '확장 프로그램으로 이동';

  @override
  String get availableSources => '이용 가능한 소스';

  @override
  String get seasons => '시즌';

  @override
  String get episodes => '에피소드';

  @override
  String get selectSourceToPlay => '재생하려면 \"이용 가능한 소스\"에서 소스를 선택하세요.';

  @override
  String episodeCountOnly(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString개의 에피소드',
    );
    return '$_temp0';
  }

  @override
  String get noEpisodesFound => '에피소드를 찾을 수 없습니다';

  @override
  String get local => '로컬';

  @override
  String get remote => '원격';

  @override
  String get torrent => '토렌트';

  @override
  String get unlock => '잠금 해제';

  @override
  String get lock => '잠금';

  @override
  String get sources => '소스';

  @override
  String get tracks => '트랙';

  @override
  String get content => '내용';

  @override
  String get stats => '통계';

  @override
  String get resize => '크기 조절';

  @override
  String get next => '다음';

  @override
  String get previous => '이전 화';

  @override
  String get pip => 'PiP 모드';

  @override
  String get rotate => '회전';

  @override
  String get windowed => '창 모드';

  @override
  String get fullscreen => '전체 화면';

  @override
  String get movieDetails => '영화 정보';

  @override
  String get showDetails => '상세 정보';

  @override
  String get tagline => '태그라인';

  @override
  String get status => '상태';

  @override
  String get releaseDate => '개봉일';

  @override
  String get firstAirDate => '첫 방영일';

  @override
  String get originalLanguage => '원어';

  @override
  String get originCountry => '제작 국가';

  @override
  String get budgetLabel => '예산';

  @override
  String get revenueLabel => '수익';

  @override
  String get paused => '일시 정지';

  @override
  String get watched => '시청 완료';

  @override
  String get watching => '시청 중';

  @override
  String get lastWatched => '마지막 시청';

  @override
  String get movie => '영화';

  @override
  String get director => '감독';

  @override
  String get creator => '제작자';

  @override
  String get showMore => '더보기';

  @override
  String get showLess => '접기';

  @override
  String get viewAll => '전체 보기';

  @override
  String get serverError => '서버 오류. 나중에 다시 시도해 주세요.';

  @override
  String get generalError => '문제가 발생했습니다.';

  @override
  String get skip => '건너뛰기';

  @override
  String get skipIntro => '오프닝 건너뛰기';

  @override
  String get skipOutro => '엔딩 건너뛰기';

  @override
  String get skipRecap => '줄거리 건너뛰기';

  @override
  String get goLive => '실시간 시청';

  @override
  String get dismiss => '닫기';

  @override
  String get trying => '시도 중';

  @override
  String get failed => '실패';

  @override
  String get selected => '선택됨';

  @override
  String get playing => '재생 중';

  @override
  String get pending => '대기 중';

  @override
  String get openSubtitles => 'OpenSubtitles';

  @override
  String get subDl => 'SubDL';

  @override
  String get subSource => 'SubSource';

  @override
  String get unmeteredQualityPreference => 'Wi-Fi 및 유선 화질 설정';

  @override
  String get mobileQualityPreference => '모바일 데이터 화질 설정';

  @override
  String get anyNoPreference => '선택 안 함';

  @override
  String get accounts => '계정';

  @override
  String get connectionFailed => '연결 실패';

  @override
  String get username => '사용자 이름';

  @override
  String get password => '비밀번호';

  @override
  String get apiKey => 'API 키';

  @override
  String get email => '이메일';

  @override
  String get openSubtitlesAuthSubtitle =>
      '더 높은 제한과 광고 없는 자막을 이용하려면 계정 정보를 입력하세요.';

  @override
  String get subDlAuthSubtitle => 'SubDL API 키를 직접 입력하거나 아래 계정 정보를 사용하여 가져오세요.';

  @override
  String get subSourceAuthSubtitle =>
      'SubSource는 즉시 작동하지만, 더 나은 안정성을 위해 개인 API 키를 추가할 수 있습니다.';

  @override
  String get qualityNotGuaranteed =>
      '화질은 보장되지 않습니다. 소스는 이 설정에 따라 정렬되며, 여러 화질을 제공하는 소스는 설정한 화질이나 그보다 낮은 가장 가까운 화질로 재생됩니다. 실제 화질은 제공자에 따라 달라집니다.';

  @override
  String get keepSourcesOriginalOrder => '소스의 원래 순서 유지';

  @override
  String get openLink => '링크 열기';

  @override
  String get diagnostics => '진단';

  @override
  String get viewLogs => '로그 보기';

  @override
  String get viewLogsSubtitle => '앱 활동 및 오류 보기';

  @override
  String get clearCache => '이미지 및 동영상 캐시 지우기';

  @override
  String get clearCacheSubtitle => '캐시된 이미지와 동영상이 차지하는 저장공간을 확보합니다';

  @override
  String get clearCacheDialogTitle => '캐시를 지우시겠습니까?';

  @override
  String get clearCacheDialogContent =>
      '캐시된 이미지와 동영상 파일이 삭제됩니다. 다운로드, 설정, 시청 기록, 확장 프로그램은 그대로 유지됩니다.';

  @override
  String get clearCacheNow => '캐시 지우기';

  @override
  String get cacheCleared => '캐시를 지웠습니다';

  @override
  String get calculating => '계산 중…';

  @override
  String get playerControls => '플레이어 컨트롤';

  @override
  String get playerControlsSubtitle => '플레이어 컨트롤 버튼 표시 또는 숨기기';

  @override
  String get showPip => 'PiP 모드 버튼';

  @override
  String get showResize => '크기 조절 버튼';

  @override
  String get showRotate => '회전 버튼';

  @override
  String get showPlaybackSpeed => '재생 속도 버튼';

  @override
  String get showVolume => '음량 버튼';

  @override
  String get showEpisodeNavigation => '이전 화/다음 화 버튼';

  @override
  String get playerNothingToPlay => '재생할 항목이 없습니다.';

  @override
  String playerCouldNotLoadSources(String error) {
    return '소스를 불러오지 못했습니다: $error';
  }

  @override
  String get playerResolutionCancelled => '취소되었습니다.';

  @override
  String get playerNoStreamsFound => '소스를 찾을 수 없습니다.';

  @override
  String get playerDrmWidevine =>
      '이 소스는 Widevine DRM을 사용하며, 이 플레이어에는 재생에 필요한 라이선스 모듈이 없습니다.';

  @override
  String get playerDrmPlayReady =>
      '이 소스는 PlayReady DRM을 사용하며, 이 플레이어에는 재생에 필요한 라이선스 모듈이 없습니다.';

  @override
  String get playerDrmLicenceServer =>
      '이 소스를 재생하려면 라이선스 서버의 복호화 키가 필요하지만, 서버에서 사용할 수 있는 키를 제공하지 않았습니다.';

  @override
  String get playerDrmUnknown => '이 소스는 암호화되어 있으며, 사용할 수 있는 복호화 키가 제공되지 않았습니다.';

  @override
  String playerPlaybackFailed(String error) {
    return '재생하지 못했습니다: $error';
  }

  @override
  String playerNoSourcesPlayable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '소스 $count개가 모두 재생되지 않았습니다.',
      one: '하나뿐인 소스가 재생되지 않았습니다.',
    );
    return '$_temp0';
  }

  @override
  String playerNoSourcesPlayableWithReason(int count, String reason) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '소스 $count개가 모두 재생되지 않았습니다 – $reason',
      one: '하나뿐인 소스가 재생되지 않았습니다 – $reason',
    );
    return '$_temp0';
  }

  @override
  String get playerPreparingTorrent => '토렌트 준비 중…';

  @override
  String playerTorrentPeers(
    int connected,
    int total,
    String speed,
    String loaded,
  ) {
    return '피어 $connected/$total · $speed · $loaded 받음';
  }

  @override
  String get playerReasonTorrentNotPrepared => '토렌트를 준비하지 못함';

  @override
  String get playerReasonNoPlayableAddress => '소스에 재생할 수 있는 주소가 없음';

  @override
  String get playerReasonLiveFeedDropped => '실시간 방송 연결이 계속 끊김';

  @override
  String get playerReasonStreamEndedEarly => '동영상이 너무 일찍 끝남';

  @override
  String get playerReasonPlaybackError => '재생 오류';

  @override
  String get playerReasonSourceStoppedResponding => '소스가 더 이상 응답하지 않음';

  @override
  String get playerReasonSourceNeverStarted => '소스가 시작되지 않음';

  @override
  String get playerReasonNetworkDropped => '네트워크 연결이 끊김';

  @override
  String get playerSourceReachable => '연결 가능';

  @override
  String get playerReasonStreamEndedBeforePlaying => '동영상이 재생되기도 전에 끝남';

  @override
  String playerFinished(String title) {
    return '\"$title\" 시청을 마쳤습니다';
  }

  @override
  String get playerReconnecting => '다시 연결하는 중…';

  @override
  String get playerWaitingForNetwork => '네트워크 연결 대기 중…';

  @override
  String get torrentStats => '토렌트 통계';

  @override
  String get original => '원본 크기';

  @override
  String playerTrackNumber(int id) {
    return '트랙 $id';
  }

  @override
  String get subtitleDelay => '자막 지연';

  @override
  String get playerSourceRestoredPrevious => '선택한 소스가 재생되지 않아 이전 소스로 되돌렸습니다.';

  @override
  String get playerTorrentFileNotReady => '이 파일은 아직 재생할 준비가 되지 않았습니다.';

  @override
  String get torrentFiles => '토렌트 내 파일 목록';

  @override
  String get audio => '오디오';

  @override
  String get noAudioTracksReported => '확인된 오디오 트랙이 없습니다';

  @override
  String get loadSubtitleFile => '자막 파일 불러오기';

  @override
  String get searchSubtitlesOnline => '온라인 검색';

  @override
  String get subtitleLanguage => '자막 언어';

  @override
  String subtitleSearchFailed(String error) {
    return '검색하지 못했습니다: $error';
  }

  @override
  String get subtitleSearchPrompt => '작품 제목을 검색해 자막을 찾아보세요.';

  @override
  String get noSubtitlesFoundTryAnother =>
      '자막을 찾을 수 없습니다. 다른 제목이나 언어로 검색하거나 연결을 확인하세요.';

  @override
  String get seedsPeers => '시드 / 피어';

  @override
  String get subtitleAppearanceNote =>
      '변경 사항은 바로 적용됩니다. 동영상을 재생하는 동안에는 플레이어의 \"자막\" 탭에 있는 \"자막 스타일\"에서도 변경할 수 있습니다.';

  @override
  String get textSize => '글자 크기';

  @override
  String get subtitleTextColour => '글자 색상';

  @override
  String get resetSubtitleAppearance => '자막 모양 초기화';

  @override
  String get resetSubtitleAppearanceSubtitle => '크기 22의 흰색 글자로 되돌립니다';

  @override
  String get subtitlePreviewSample => '다람쥐 헌 쳇바퀴에 타고파';

  @override
  String get colorWhite => '흰색';

  @override
  String get colorYellow => '노란색';

  @override
  String get colorCyan => '청록색';

  @override
  String get colorGreen => '초록색';

  @override
  String get colorMagenta => '자홍색';

  @override
  String get colorRed => '빨간색';

  @override
  String get colorBlack => '검은색';

  @override
  String get colorDarkGrey => '진한 회색';

  @override
  String get subtitleStyle => '자막 스타일';

  @override
  String get subtitleBackgroundOpacity => '배경 불투명도';

  @override
  String get subtitleOutline => '윤곽선';

  @override
  String get subtitleOutlineNone => '없음';

  @override
  String get subtitleOutlineThin => '얇게';

  @override
  String get subtitleOutlineNormal => '보통';

  @override
  String get subtitleOutlineThick => '두껍게';

  @override
  String get subtitlePosition => '위치';

  @override
  String get subtitlePositionBottom => '하단';

  @override
  String subtitlePositionRaised(int percent) {
    return '+$percent%';
  }

  @override
  String get subtitleBold => '굵게';

  @override
  String get subtitleFont => '글꼴';

  @override
  String get subtitleFontDefault => '기본값';

  @override
  String get subtitleFontSerif => '세리프';

  @override
  String get subtitleFontMonospace => '고정폭';

  @override
  String get subtitleTextOpacity => '글자 불투명도';

  @override
  String subtitlePercent(int percent) {
    return '$percent%';
  }

  @override
  String get subtitleEncoding => '인코딩';

  @override
  String get subtitleEncodingAuto => '자동';

  @override
  String get subtitleEncodingCentralEuropean => '중앙유럽어';

  @override
  String get subtitleEncodingCyrillic => '키릴 문자';

  @override
  String get subtitleEncodingWestern => '서유럽어';

  @override
  String get subtitleEncodingGreek => '그리스어';

  @override
  String get subtitleEncodingTurkish => '튀르키예어';

  @override
  String get subtitleEncodingHebrew => '히브리어';

  @override
  String get subtitleEncodingArabic => '아랍어';

  @override
  String get subtitleEncodingBaltic => '발트어';

  @override
  String get subtitleEncodingVietnamese => '베트남어';

  @override
  String get stepperDecrease => '값 줄이기';

  @override
  String get stepperIncrease => '값 늘리기';

  @override
  String get playerNowPlaying => '지금 재생 중';

  @override
  String get playerQualityFilterDropped => '화질 설정에 맞는 소스가 없어 모든 소스를 표시합니다.';

  @override
  String playerSeeders(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '시더 $count명',
    );
    return '$_temp0';
  }

  @override
  String get playerFiles => '파일';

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
    return '$count분';
  }

  @override
  String get audioDelay => '오디오 지연';

  @override
  String get subtitleSearchTitleFallback =>
      '이 작품의 ID와 일치하는 자막이 없습니다. 대신 제목이 일치하는 결과를 표시합니다.';

  @override
  String get subtitleSearchSeasonFallback =>
      '이 에피소드의 자막이 없습니다. 시즌 전체의 자막을 표시하므로 파일 이름에서 에피소드 번호를 확인하세요.';

  @override
  String get sourcesSearching => '스크레이퍼 검색 중…';

  @override
  String get sourcesEmptyFiltered => '현재 필터와 일치하는 소스가 없습니다.';

  @override
  String get sourcesEmptyAllFailed =>
      '모든 스크레이퍼가 실패했습니다. 연결을 확인하거나 스크레이퍼를 업데이트하세요.';

  @override
  String sourcesEmptySomeFailed(int failed, int total) {
    return '소스를 찾을 수 없습니다. 스크레이퍼 $total개 중 $failed개가 실패했습니다.';
  }

  @override
  String get sourcesEmptyNothingFound => '보유한 스크레이퍼 중 이 작품을 가진 것이 없습니다.';

  @override
  String get subtitleDefault => '기본 자막 설정';

  @override
  String get subtitleDefaultAuto => '자동';

  @override
  String get subtitleDefaultAutoDetail =>
      '소스에서 선택한 자막으로 동영상을 시작합니다. 설정한 자막 언어가 소스에 있으면 그 언어를 우선 사용합니다.';

  @override
  String get subtitleDefaultOffDetail =>
      '자막 없이 동영상을 시작합니다. 플레이어의 \"자막\" 메뉴에서 언제든지 자막을 켤 수 있습니다.';

  @override
  String get audioLanguage => '오디오 언어';

  @override
  String get audioLanguageAuto => '자동';

  @override
  String get audioLanguageAutoDetail => '소스에서 선택한 오디오로 동영상을 시작합니다.';

  @override
  String get networkBuffer => '네트워크 버퍼';

  @override
  String playerGettingLinks(String plugin) {
    return '$plugin에서 소스를 가져오는 중…';
  }

  @override
  String get playerSourceChecking => '확인 중…';

  @override
  String get playerSourceOpening => '여는 중…';

  @override
  String get playerSourceNotChecked => '확인 안 됨';

  @override
  String get playerReasonNoAnswer => '링크에서 응답이 없음';

  @override
  String get playerSourceUnplayable => '재생 불가';

  @override
  String get playerSourceCannotSeek => '구간 이동 불가';

  @override
  String get playerSourceNotVideo => '동영상 아님';

  @override
  String get nuvioPlugins => 'Nuvio 플러그인';

  @override
  String get stremioAddons => 'Stremio 애드온';

  @override
  String get addonSourcesSearchTooltip => '소스 목록 검색';

  @override
  String get addonSourcesCloseSearchTooltip => '검색 닫기';

  @override
  String get addonSourcesSearchHint => '애드온, 제공자, 화질…';

  @override
  String get cloudStream => 'CloudStream';

  @override
  String get searchTagSkyStream => 'SkyStream';

  @override
  String get searchTagStremio => 'Stremio';

  @override
  String get searchTagNuvio => 'Nuvio';

  @override
  String get cloudStreamExtensions => 'CloudStream 확장 프로그램';

  @override
  String get cloudStreamExtensionsSubtitle =>
      'CloudStream(.cs3) 확장 프로그램 설치 및 관리';

  @override
  String get cloudStreamOn => '설치된 확장 프로그램의 제공자가 홈, 검색, 제공자 목록에 표시됩니다.';

  @override
  String get cloudStreamOff =>
      '꺼짐: CloudStream 확장 프로그램을 불러오지 않으며, 해당 제공자는 어디에도 표시되지 않습니다. 제거되는 항목은 없습니다.';

  @override
  String cloudStreamUpdatesAvailable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '업데이트 $count개 가능',
    );
    return '$_temp0';
  }

  @override
  String get cloudStreamRemove => '제거';

  @override
  String cloudStreamProviders(String names) {
    return '제공자: $names';
  }

  @override
  String get cloudStreamUpdate => '업데이트';

  @override
  String cloudStreamUninstalled(String name) {
    return '$name 제거됨';
  }

  @override
  String get clearanceVerify => '인증';

  @override
  String checksCheckingAll(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '사이트 $count개 로봇 인증 자동 진행 중…',
    );
    return '$_temp0';
  }

  @override
  String checksNeedYou(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '사이트 $count개 로봇 인증 필요',
    );
    return '$_temp0';
  }

  @override
  String checksCleared(int count) {
    return '$count개 인증 완료';
  }

  @override
  String checksChecking(int count) {
    return '$count개 인증 중';
  }

  @override
  String checksFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count개 인증 불가',
    );
    return '$_temp0';
  }

  @override
  String checksOpening(String site) {
    return '$site 로봇 인증 여는 중…';
  }

  @override
  String get checksVerifyAll => '모두 인증';

  @override
  String get checksShow => '사이트 표시';

  @override
  String get checksHide => '사이트 숨기기';

  @override
  String get checkStateNeedsYou => '직접 간단한 인증을 해야 합니다';

  @override
  String get checkStateCleared => '인증 완료';

  @override
  String get checkStateSearchingAgain => '인증 완료 · 다시 검색 중…';

  @override
  String get checkStateUnreachable => '사이트에 연결할 수 없습니다';

  @override
  String get checkStateBlocked => '사이트에서 차단되었으니 VPN을 끄고 시도해 보세요';

  @override
  String checkStateSentElsewhere(String host) {
    return '$host 주소로 이동되어 확장 프로그램 업데이트가 필요할 수 있습니다';
  }

  @override
  String get checkStateStillNotCleared => '아직 인증되지 않았습니다';

  @override
  String get checkStateOutdated =>
      '이 사이트의 로봇 인증을 통과하려면 Android System WebView를 업데이트하세요';

  @override
  String get checkStateTooOld => '이 기기의 브라우저가 너무 오래되어 이 사이트의 로봇 인증을 통과할 수 없습니다';

  @override
  String get checkStateIneffective =>
      '인증은 통과했지만 이 사이트에서 여전히 SkyStream을 거부합니다. 몇 분 후에 다시 시도해 주세요.';

  @override
  String get checkStateKeepsAsking =>
      '이 사이트에서 인증을 계속 요구합니다. 나중에 시도하거나 VPN을 끄고 시도해 보세요.';

  @override
  String get checkUpdateWebView => '업데이트';

  @override
  String get checkAskAgain => '다시 묻기';

  @override
  String get checkQuietNote => '자동으로 열리지 않습니다';

  @override
  String checkMovedFrom(String site) {
    return '$site에서 이전됨';
  }

  @override
  String get checkCloudStreamExtension => 'CloudStream 확장 프로그램';

  @override
  String checkLineChecking(String site, int seconds) {
    return '$site 로봇 인증 자동 진행 중… $seconds초';
  }

  @override
  String checkLineNeedsYou(String site) {
    return '$site에서 간단한 로봇 인증을 요구합니다';
  }

  @override
  String get extensionSheetCantShow => '이 부분은 아직 SkyStream에서 표시할 수 없습니다.';

  @override
  String get extensionSheetClose => '닫기';

  @override
  String get extensionSheetForceClose => '강제로 닫기';

  @override
  String get extensionSheetMore => '더보기';

  @override
  String extensionSheetError(String error) {
    return '확장 프로그램에서 처리하지 못했습니다: $error';
  }

  @override
  String get extensionSheetFieldHint => '여기에 입력';

  @override
  String get extensionCopied => '복사됨';

  @override
  String get extensionOpenLink => '링크 열기';

  @override
  String get swipeAgainToBoost => '100%를 넘기려면 위로 한 번 더 스와이프하세요';

  @override
  String get showStatusOngoing => '방영 중';

  @override
  String get showStatusCompleted => '완결';

  @override
  String get comingSoon => '공개 예정';

  @override
  String episodeAirsOn(String date) {
    return '$date 방영';
  }

  @override
  String seasonNumberAndName(Object number, String name) {
    return '시즌 $number: $name';
  }

  @override
  String castLine(String names) {
    return '출연: $names';
  }

  @override
  String get actorRoleMain => '주연';

  @override
  String get actorRoleSupporting => '조연';

  @override
  String get actorRoleBackground => '단역';

  @override
  String get playerQuality => '화질';

  @override
  String get playerQualityAuto => '자동';

  @override
  String playerQualityAutoPlaying(String height) {
    return '자동 · $height';
  }

  @override
  String get networkBufferAuto => '자동(권장)';

  @override
  String get networkBufferAutoHint => '동영상마다 비트레이트와 이 기기의 메모리에 맞춰 크기를 정합니다.';

  @override
  String get devQoeLog => 'QoE 로그';

  @override
  String get devQoeLogSubtitle => '재생 시간 정보를 앱 로그에 기록합니다';

  @override
  String get playerGoLive => '실시간으로 이동';

  @override
  String playerBehindLive(String time) {
    return '실시간보다 $time 늦음';
  }

  @override
  String devDisplayReadout(int width, int height, String ratio) {
    return '화면: $width × $height dp, $ratio×';
  }

  @override
  String get windowMinimize => '최소화';

  @override
  String get windowMaximize => '최대화';

  @override
  String get windowRestore => '이전 크기로 복원';

  @override
  String get windowStayOnTop => '항상 위에 표시';

  @override
  String get menuWindow => '윈도우';

  @override
  String get menuStayOnTop => '항상 위에 표시';

  @override
  String get menuDisableStayOnTop => '항상 위에 표시 끄기';

  @override
  String get migrationTitle => '라이브러리 업데이트 중';

  @override
  String get migrationBody =>
      '업데이트 후 한 번만 진행됩니다. 시청 기록, 즐겨찾기, 다운로드, 설정이 그대로 옮겨집니다.';

  @override
  String migrationProgress(int step, int steps) {
    return '$steps단계 중 $step단계';
  }

  @override
  String get migrationStalled => '지난 두 번 모두 라이브러리 업데이트를 마치지 못했습니다.';

  @override
  String get storageNewerTitle => '더 최신 버전의 SkyStream에서 만든 라이브러리입니다';

  @override
  String get storageNewerBody =>
      '라이브러리를 열려면 최신 버전의 SkyStream을 설치하세요. 이 기기에서 변경된 것은 없습니다.';

  @override
  String get safeStartNotice => '두 번 연속 시작하지 못해 확장 프로그램 없이 SkyStream을 시작했습니다.';

  @override
  String get extensionsOffThisLaunch =>
      '앱이 제대로 시작되지 않아 이번 실행에서는 확장 프로그램이 꺼져 있습니다. 다음에 실행할 때 다시 불러옵니다.';

  @override
  String get checkForUpdates => '업데이트 확인';

  @override
  String get addAddon => '애드온 추가';

  @override
  String get switchOn => '켜기';

  @override
  String get switchOff => '끄기';

  @override
  String get catalogLastCheckFailed => '마지막 확인에 실패했습니다';

  @override
  String get catalogErrorNotARepository => '저장소 주소가 아닙니다';

  @override
  String get catalogErrorUnreachable => '연결할 수 없습니다';

  @override
  String get catalogErrorNeedsPerson => '사이트에서 로봇 인증을 요구하므로 사이트를 열어 인증을 통과하세요';

  @override
  String get catalogErrorTooLarge => '너무 커서 불러올 수 없습니다';

  @override
  String get catalogErrorBadArchive => '다운로드한 파일이 사용할 수 있는 플러그인이 아닙니다';

  @override
  String get catalogErrorIncompatible => '이 버전의 앱에서는 작동하지 않습니다';

  @override
  String get catalogErrorAlreadyAdded => '이미 추가되어 있습니다';

  @override
  String get catalogErrorSystemOff => '먼저 CloudStream을 켜세요';

  @override
  String get catalogErrorNotListed => '저장소 목록에 더 이상 없습니다';

  @override
  String get catalogErrorNameClash => '스크레이퍼 두 개의 파일 이름이 같습니다';

  @override
  String get catalogErrorUnexpected => '문제가 발생했습니다';

  @override
  String get repositoryGeneric => '저장소';

  @override
  String get addonGeneric => '애드온';

  @override
  String extensionsNewRepositoriesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '새 저장소 $count개',
    );
    return '$_temp0';
  }

  @override
  String get searchNoExtensions => '검색하려면 확장 프로그램을 추가하세요';

  @override
  String get searchSectionLoadFailed => '불러오지 못했습니다';

  @override
  String get extensionFailedTimeout => '응답하는 데 너무 오래 걸렸습니다';

  @override
  String get extensionFailedCheck => '사이트에서 로봇 인증을 요구합니다';

  @override
  String get extensionFailedOffline => '연결하지 못했습니다';

  @override
  String get extensionCutShort => '응답하기 전에 중지되었습니다';

  @override
  String get titleMissing => '이 작품의 확장 프로그램이 설치되어 있지 않거나 꺼져 있습니다';

  @override
  String get titleExtensionFailed => '이 작품의 확장 프로그램을 불러오지 못했습니다';

  @override
  String get titleWaiting => '확장 프로그램을 불러올 때까지 기다리는 중';

  @override
  String get titleNotDescribed => '이 작품의 정보를 제공하는 애드온이 없습니다';

  @override
  String get noStreamsFound => '소스를 찾을 수 없습니다';

  @override
  String get checkingDebrid => 'Debrid 확인 중…';

  @override
  String get titleNeedsTmdbKey => '이 작품을 보려면 TMDB 키가 필요합니다';

  @override
  String get titleTmdbKeyRefused => 'TMDB에서 키를 거부했습니다';

  @override
  String get titleNoDetails => '이 작품의 상세 정보가 없습니다';

  @override
  String get titleNotLinked => '이 애니메이션은 TMDB에 연결되어 있지 않아 소스를 찾을 수 없습니다';

  @override
  String get gridEmpty => '표시할 항목이 없습니다';

  @override
  String get gridLoadFailed => '목록을 불러오지 못했습니다';

  @override
  String get gridMoreFailed => '더 불러오지 못했습니다';

  @override
  String get gridUnavailable => '이 목록은 이용할 수 없습니다';

  @override
  String get chooseProvider => '제공자 선택';

  @override
  String get homeFirstRunTitle => '시작하려면 제공자를 추가하세요';

  @override
  String get homeFirstRunBody =>
      'SkyStream에는 콘텐츠가 포함되어 있지 않습니다. 콘텐츠는 직접 추가한 저장소의 제공자가 제공합니다.';

  @override
  String get homeStepAddRepository => '저장소 추가';

  @override
  String get homeStepInstallProvider => '제공자 설치';

  @override
  String get homeSelectBody => '홈에 표시할 제공자를 선택하거나 \"확장 프로그램\"에서 설치하세요.';

  @override
  String get homeNothingTitle => '홈에 표시되는 내용이 없습니다';

  @override
  String get homeNothingBody =>
      '표시 중인 제공자가 없습니다. 제공자를 선택하거나 \"탐색\"에서 작품을 찾아보세요.';

  @override
  String get exploreTitles => '작품 탐색';

  @override
  String homeUnavailableTitle(String provider) {
    return '$provider 제공자를 이용할 수 없습니다';
  }

  @override
  String get homeUnavailableBody =>
      '제거되었거나 꺼져 있거나 불러오지 못했을 수 있습니다. 홈의 제공자 선택은 그대로 유지됩니다.';

  @override
  String homeLoadFailedTitle(String provider) {
    return '$provider 제공자를 불러오지 못했습니다';
  }

  @override
  String get youreOffline => '오프라인 상태입니다';

  @override
  String get wifiSignInTitle => '이 Wi-Fi는 로그인이 필요합니다';

  @override
  String get wifiSignInBody => '로그인하기 전에는 아무것도 불러올 수 없습니다.';

  @override
  String get wifiSignInOpen => 'Wi-Fi 로그인';

  @override
  String get wifiSignInNotOpened => '로그인 페이지를 열지 못했습니다. 기기의 Wi-Fi 설정을 여세요.';

  @override
  String homeProviderEmpty(String provider) {
    return '$provider에 표시할 작품이 없습니다';
  }

  @override
  String get homeOfflineSaved => '오프라인 · 지난번 목록 표시 중';

  @override
  String get homeUpdateFailedSaved => '새로고침 실패 · 지난번 목록 표시 중';

  @override
  String get homeOneProviderAtATime => '홈에는 한 번에 제공자 하나만 표시됩니다';

  @override
  String get homeShowNothing => '홈에 아무것도 표시하지 않음';

  @override
  String get searchProviders => '제공자 검색';

  @override
  String get addToBookmarks => '즐겨찾기에 추가';

  @override
  String get removeFromBookmarks => '즐겨찾기에서 제거';

  @override
  String get bookmarkAddFailed => '즐겨찾기에 추가하지 못했습니다';

  @override
  String get moreOptions => '옵션 더보기';

  @override
  String get keyHintEnter => 'Enter';

  @override
  String get keyHintDelete => 'Del';

  @override
  String homeSlidePosition(int number, int count) {
    return '$count개 중 $number번째';
  }

  @override
  String get homePauseSlideshow => '슬라이드쇼 일시 중지';

  @override
  String get homePlaySlideshow => '슬라이드쇼 재생';

  @override
  String get homeMoreInfo => '상세 정보';

  @override
  String get viewDetailsAction => '상세 보기';

  @override
  String get clearWatchHistoryTitle => '시청 기록을 지우시겠습니까?';

  @override
  String get clearWatchHistoryBody =>
      '지금까지 시청한 모든 작품이 \"기록\"과 \"계속 시청하기\"에서 삭제됩니다. 즐겨찾기와 다운로드는 유지됩니다.';

  @override
  String homeMinutesLeft(int minutes) {
    return '$minutes분 남음';
  }

  @override
  String get homeLiveChannel => '실시간 채널';

  @override
  String get removeFromHistoryAction => '기록에서 삭제';

  @override
  String get removeFromTraktAction => 'Trakt에서 제거';

  @override
  String get syncedFromTrakt => 'Trakt에서 동기화됨';

  @override
  String removeFromTraktTitle(String title) {
    return 'Trakt에서 \"$title\" 작품을 제거하시겠습니까?';
  }

  @override
  String get removeFromTraktBody =>
      'Trakt 계정과 동기화되는 모든 기기에서 이 작품의 시청 진행 상황이 제거됩니다. 이 기기의 시청 기록은 유지됩니다.';

  @override
  String get syncedRemoveFailed => 'Trakt에서 제거하지 못했습니다';

  @override
  String searchResultsFor(String query) {
    return '\"$query\" 검색 결과';
  }

  @override
  String get searchScopeAll => '모든 제공자';

  @override
  String searchOnlyProvider(String provider) {
    return '$provider만';
  }

  @override
  String get searchClearQuery => '검색어 지우기';

  @override
  String get searchChipPending => '…';

  @override
  String get searchChipNone => '· 없음';

  @override
  String get searchChipFailed => '실패';

  @override
  String get searchChipFailedRetry => '실패 · 재시도';

  @override
  String searchChipCutShortRetry(int count) {
    return '$count개 · 재시도';
  }

  @override
  String searchChipLabelResults(String provider, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '결과 $count개',
    );
    return '$provider, $_temp0';
  }

  @override
  String searchChipLabelSearching(String provider) {
    return '$provider, 검색 중';
  }

  @override
  String searchChipLabelNone(String provider) {
    return '$provider, 결과 없음';
  }

  @override
  String searchChipLabelFailed(String provider) {
    return '$provider, 검색 실패';
  }

  @override
  String searchChipLabelFailedRetry(String provider) {
    return '$provider, 검색 실패. 재시도';
  }

  @override
  String searchChipLabelCutShortRetry(String provider, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '지금까지 결과 $count개',
    );
    return '$provider, $_temp0. 재시도';
  }

  @override
  String searchSectionResults(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '결과 $count개',
    );
    return '$_temp0';
  }

  @override
  String get searchTypeLive => '실시간';

  @override
  String searchHitCaption(String type, String year) {
    return '$type · $year';
  }

  @override
  String get searchIdleTitle => '제공자에서 작품을 검색하세요';

  @override
  String searchNoResultsFor(String query) {
    return '\"$query\" 검색 결과가 없습니다';
  }

  @override
  String get searchAllProviders => '모든 제공자에서 검색';

  @override
  String get searchFailedTitle => '검색하지 못했습니다';

  @override
  String get searchSuggestions => '추천 검색어';

  @override
  String get searchClearRecents => '지우기';

  @override
  String get searchClearRecentsTitle => '최근 검색어를 지우시겠습니까?';

  @override
  String get searchClearRecentsBody => '\"검색\"과 \"탐색\"의 검색창에서 모두 지워집니다.';

  @override
  String searchFillSuggestion(String title) {
    return '검색창에 \"$title\" 입력';
  }

  @override
  String get clearRecentSearches => '최근 검색어 지우기';

  @override
  String get searchBackClears => '뒤로 버튼: 검색 지우기';

  @override
  String get letterGridSpace => '공백';

  @override
  String get letterGridBackspace => '한 글자 지우기';

  @override
  String get letterGridKeyboard => '시스템 키보드';

  @override
  String get exploreFilters => '필터';

  @override
  String exploreFiltersActive(int count) {
    return '필터, $count개 적용됨';
  }

  @override
  String get exploreGenre => '장르';

  @override
  String get exploreYear => '연도';

  @override
  String get exploreRating => '평점';

  @override
  String get exploreTitleLanguage => '제목 언어';

  @override
  String get exploreAnyGenre => '모든 장르';

  @override
  String get exploreAnyYear => '모든 연도';

  @override
  String get exploreAnyRating => '모든 평점';

  @override
  String exploreRatingAtLeast(int rating) {
    return '평점 $rating점 이상';
  }

  @override
  String exploreLanguageChip(String language) {
    return '언어: $language';
  }

  @override
  String exploreTitleLanguageChip(String language) {
    return '제목 언어: $language';
  }

  @override
  String get exploreClear => '지우기';

  @override
  String get exploreDone => '완료';

  @override
  String get exploreRemoveFilter => '필터 제거';

  @override
  String get exploreTitleRomaji => '로마자';

  @override
  String get exploreTitleNative => '원어';

  @override
  String get exploreTrendingTvShows => '지금 뜨는 드라마';

  @override
  String get exploreAiringToday => '오늘 방영';

  @override
  String get exploreAnimeTrending => '지금 뜨는 작품';

  @override
  String get exploreAnimeAiredRecently => '최근 방영 시작';

  @override
  String get exploreAnimeTopSeason => '이번 시즌 최고작';

  @override
  String get exploreAnimeBestLastSeason => '지난 시즌 최고작';

  @override
  String get exploreNeedsTmdbKey => '\"탐색\"을 이용하려면 TMDB 키가 필요합니다';

  @override
  String get exploreNeedsTmdbKeyHint =>
      '영화와 드라마는 TMDB에서 가져옵니다. 애니메이션과 Stremio에는 키가 필요 없습니다.';

  @override
  String get exploreRowFailed => '이 목록을 불러오지 못했습니다';

  @override
  String get exploreLoadFailed => '탐색 페이지를 불러오지 못했습니다';

  @override
  String exploreRated(String score) {
    return '★ $score';
  }

  @override
  String get titleTmdbUnreachable => 'TMDB에 연결할 수 없어 소스를 찾을 수 없습니다';

  @override
  String get sourcesCached => '캐시됨';

  @override
  String get sourcesOpensApp => '외부 앱';

  @override
  String get libraryHistory => '기록';

  @override
  String get libraryNoDownloadsHint =>
      '다운로드한 영화와 에피소드는 오프라인에서도 여기에서 재생할 수 있습니다.';

  @override
  String get libraryNoBookmarks => '아직 즐겨찾기가 없습니다';

  @override
  String get libraryNoBookmarksHint => '작품의 상세 페이지에서 즐겨찾기에 추가하면 여기에 표시됩니다.';

  @override
  String get libraryNoHistory => '아직 기록이 없습니다';

  @override
  String get libraryNoHistoryHint => '시청한 작품이 여기에 표시됩니다.';

  @override
  String get libraryDownloadsFailed => '다운로드를 불러오지 못했습니다';

  @override
  String get libraryBookmarksFailed => '즐겨찾기를 불러오지 못했습니다';

  @override
  String get libraryHistoryFailed => '시청 기록을 불러오지 못했습니다';

  @override
  String get bookmark => '즐겨찾기';

  @override
  String get settingsFullScreenLine =>
      '앱이 화면을 가득 채우고 플레이어가 TV용 레이아웃을 사용합니다. TV에 연결한 컴퓨터에 알맞습니다.';

  @override
  String get settingsGeneralLine => '언어, 시작 탭, 시청 기록';

  @override
  String get settingsSystemDefault => '시스템 기본값';

  @override
  String get settingsWatchHistoryOn => '\"계속 시청하기\"에 사용됩니다';

  @override
  String get searchChipSiteCheck => '로봇 인증';

  @override
  String searchChipLabelSiteCheck(String provider) {
    return '$provider, 로봇 인증 대기 중';
  }

  @override
  String get searchCheckStateChecking => '자동 인증 중…';

  @override
  String get searchCheckStateOpening => '로봇 인증 여는 중…';

  @override
  String get sourcesOpen => '열기';

  @override
  String get sourcesPeerToPeer => 'P2P';

  @override
  String extensionFailedBlocked(String host) {
    return '$host에서 연결을 차단했으니 VPN을 끄고 시도해 보세요';
  }

  @override
  String extensionFailedHttp(String host, String status) {
    return '$host에서 오류 $status 응답을 보냈습니다';
  }

  @override
  String get extensionNotHandled => '이 유형의 작품은 지원하지 않습니다';

  @override
  String sourcesOfSystem(String system) {
    return '$system 소스';
  }

  @override
  String get sourcesAsking => '애드온에서 검색 중…';

  @override
  String get sourcesSearchingLinks => '소스 검색 중…';

  @override
  String sourcesFromAddons(int links, int addons) {
    String _temp0 = intl.Intl.pluralLogic(
      addons,
      locale: localeName,
      other: '애드온 $addons개',
    );
    String _temp1 = intl.Intl.pluralLogic(
      links,
      locale: localeName,
      other: '소스 $links개',
    );
    return '$_temp0의 $_temp1';
  }

  @override
  String sourcesFound(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '소스 $count개 찾음',
    );
    return '$_temp0';
  }

  @override
  String sourcesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '소스 $count개',
    );
    return '$_temp0';
  }

  @override
  String sourcesCountUnavailable(int count, int unavailable) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '소스 $count개',
    );
    return '$_temp0, $unavailable개 이용 불가';
  }

  @override
  String sourcesWorking(int count) {
    return '$count개 이용 가능';
  }

  @override
  String sourcesWorkingUnavailable(int working, int unavailable) {
    return '$working개 이용 가능, $unavailable개 이용 불가';
  }

  @override
  String sourcesUnavailable(int count) {
    return '$count개 이용 불가';
  }

  @override
  String get sourcesTopPick => '추천 소스';

  @override
  String sourcesReady(int count) {
    return '바로 재생 가능($count개)';
  }

  @override
  String get sourcesTested => '테스트 통과';

  @override
  String get sourcesDirect => '직접 링크';

  @override
  String get sourcesNoneForTitle => '이 작품의 소스가 없습니다';

  @override
  String get sourcesWaiting => '대기 중…';

  @override
  String sourcesBlocked(int status) {
    return '차단됨($status)';
  }

  @override
  String sourcesNotFound(int status) {
    return '찾을 수 없음($status)';
  }

  @override
  String get sourcesUnreachable => '연결 불가';

  @override
  String get sourcesTimedOut => '시간 초과';

  @override
  String get sourcesClearFilters => '필터 지우기';

  @override
  String get sourcesEmptyNoneOn =>
      '소스를 찾는 애드온이나 스크레이퍼가 켜져 있지 않습니다. \"확장 프로그램\"에서 추가하세요.';

  @override
  String get sourcesEmptyNoId => '이 작품에는 TMDB 또는 IMDb ID가 없어 소스를 찾을 수 없습니다';

  @override
  String get sourcesEmptyNotHandledAddons => '이 유형의 작품에 소스를 제공하는 애드온이 없습니다.';

  @override
  String get sourcesEmptyNotHandledScrapers =>
      '이 유형의 작품에 소스를 제공하는 스크레이퍼가 없습니다.';

  @override
  String get sourcesEmptyNotHandledBoth =>
      '이 유형의 작품에 소스를 제공하는 애드온이나 스크레이퍼가 없습니다.';

  @override
  String get sourcesEmptyNothingFoundAddons => '이 작품의 소스를 찾은 애드온이 없습니다.';

  @override
  String get sourcesEmptyNothingFoundBoth => '이 작품의 소스를 찾은 애드온이나 스크레이퍼가 없습니다.';

  @override
  String get sourcesEmptyAllFailedAddons =>
      '모든 애드온이 실패했습니다. 연결을 확인하거나 애드온을 업데이트하세요.';

  @override
  String get sourcesEmptyAllFailedBoth =>
      '모든 애드온과 스크레이퍼가 실패했습니다. 연결을 확인하거나 확장 프로그램을 업데이트하세요.';

  @override
  String sourcesEmptySomeFailedAddons(int failed, int total) {
    return '소스를 찾을 수 없습니다. 애드온 $total개 중 $failed개가 실패했습니다.';
  }

  @override
  String sourcesEmptySomeFailedBoth(int failed, int total) {
    return '소스를 찾을 수 없습니다. 애드온과 스크레이퍼 $total개 중 $failed개가 실패했습니다.';
  }

  @override
  String get bookmarkRemoved => '즐겨찾기에서 제거했습니다';

  @override
  String get libraryUndo => '실행 취소';

  @override
  String get libraryCantOpen => '여기에서는 이 작품을 열 수 없습니다.';

  @override
  String get libraryRemoveFailed => '제거하지 못했습니다. 다시 시도해 주세요.';

  @override
  String get libraryStillLoading => '확장 프로그램을 아직 불러오는 중입니다. 잠시 후 다시 시도해 주세요.';

  @override
  String get historyTitle => '시청 기록';

  @override
  String get historyOff => '\"시청 기록 남기기\"가 꺼져 있어 새 기록이 추가되지 않습니다.';

  @override
  String get libraryDownloadQueue => '다운로드 목록';

  @override
  String get libraryInProgress => '진행 중';

  @override
  String libraryCountDownloading(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString개 다운로드 중';
  }

  @override
  String libraryCountQueued(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString개 순서 대기 중';
  }

  @override
  String libraryCountWaiting(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString개 대기 중';
  }

  @override
  String libraryCountPaused(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString개 일시 중지됨';
  }

  @override
  String libraryCountFailed(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString개 실패';
  }

  @override
  String libraryCountDone(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString개 완료';
  }

  @override
  String get libraryStatusQueued => '순서 대기 중';

  @override
  String get libraryStatusStarting => '시작 중';

  @override
  String get libraryStatusWaiting => '대기 중';

  @override
  String get libraryReasonNoSpace => '저장공간 부족';

  @override
  String get libraryReasonConnection => '연결 끊김';

  @override
  String get libraryReasonNoAccess => '폴더에 접근할 수 없음';

  @override
  String get libraryReasonLink => '링크가 더 이상 작동하지 않음';

  @override
  String get libraryReasonNoLink => '소스를 찾을 수 없음';

  @override
  String get libraryFindsLink => '새 링크 찾는 중';

  @override
  String get libraryReasonUnsupported => '저장할 수 없는 유형';

  @override
  String get libraryFileGone => '파일을 찾을 수 없습니다. 이동되었거나 삭제되었습니다.';

  @override
  String get libraryFileOutOfReach =>
      '폴더에 접근할 수 없습니다. 카드나 드라이브가 연결되어 있는지 확인하세요.';

  @override
  String libraryEpisodeNamed(String number, String name) {
    return '$number: $name';
  }

  @override
  String get libraryShowEpisodes => '에피소드 표시';

  @override
  String get libraryHideEpisodes => '에피소드 숨기기';

  @override
  String libraryArrived(String received, String total) {
    return '$received / $total';
  }

  @override
  String libraryArrivedAbout(String received, String total) {
    return '$received / 약 $total';
  }

  @override
  String librarySizeGb(String size) {
    return '${size}GB';
  }

  @override
  String librarySizeMb(String size) {
    return '${size}MB';
  }

  @override
  String librarySizeAbout(String size) {
    return '약 $size';
  }

  @override
  String get settingsGroupPreferences => '환경설정';

  @override
  String get settingsGroupApp => '앱';

  @override
  String get settingsSkystreamLine => '저장소 및 확장 프로그램';

  @override
  String get settingsNuvioLine => '소스를 찾는 스크레이퍼';

  @override
  String get settingsStremioLine => '카탈로그, 소스, 자막';

  @override
  String get settingsAppLine => '개발자 옵션';

  @override
  String get settingsAboutLine => '개발자, 커뮤니티, 버전';

  @override
  String get settingsNotSaved => '저장하지 못했습니다. 앱을 닫을 때까지만 적용됩니다.';

  @override
  String get settingsSkystream => 'SkyStream 제공자';

  @override
  String get settingsApp => '앱 데이터 및 개발자';

  @override
  String sourceNumber(int number) {
    return '소스 $number';
  }

  @override
  String get librarySelect => '선택';

  @override
  String librarySelectedCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString개 선택됨';
  }

  @override
  String librarySelectedOf(int selected, int count) {
    final intl.NumberFormat selectedNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String selectedString = selectedNumberFormat.format(selected);
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString개 중 $selectedString개 선택됨';
  }

  @override
  String get librarySelectAll => '모두 선택';

  @override
  String get libraryDeselectAll => '모두 해제';

  @override
  String get libraryCancelSelection => '선택 취소';

  @override
  String get librarySelectDone => '완료';

  @override
  String get libraryDeleteSelected => '선택 항목 삭제';

  @override
  String libraryDeleteCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString개 삭제';
  }

  @override
  String get libraryDeleteOne => '이 다운로드를 삭제하시겠습니까?';

  @override
  String libraryDeleteEpisodes(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '에피소드 $countString개를 삭제하시겠습니까?',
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
      other: '다운로드 $countString개를 삭제하시겠습니까?',
    );
    return '$_temp0';
  }

  @override
  String libraryDeleteOneBody(String name) {
    return '이 기기에서 $name 파일이 삭제됩니다.';
  }

  @override
  String libraryDeleteManyBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '이 기기에서 삭제됩니다.',
    );
    return '$_temp0';
  }

  @override
  String libraryDeleteFrees(String size) {
    return '$size의 저장공간이 확보됩니다.';
  }

  @override
  String libraryDeletePartBody(String name) {
    return '$name 파일 중 지금까지 받은 부분이 삭제됩니다.';
  }

  @override
  String libraryDeletePartsBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '이 다운로드에서 지금까지 받은 부분이 삭제됩니다.',
    );
    return '$_temp0';
  }

  @override
  String get libraryRemoveQuestion => '목록에서 제거하시겠습니까?';

  @override
  String libraryRemoveGone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '파일이 더 이상 없습니다.',
    );
    return '$_temp0';
  }

  @override
  String libraryRemoveOutOfReach(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '지금은 파일에 접근할 수 없으므로 파일은 그대로 남습니다.',
    );
    return '$_temp0';
  }

  @override
  String libraryRefusedOne(String name) {
    return '$name 파일을 삭제하지 못했습니다';
  }

  @override
  String libraryRefusedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '다운로드 $count개를 삭제하지 못했습니다',
    );
    return '$_temp0';
  }

  @override
  String libraryRefusedBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '파일은 그대로 남아 있습니다. 목록에서만 제거하시겠습니까?',
    );
    return '$_temp0';
  }

  @override
  String get libraryKeep => '유지';

  @override
  String libraryStayOutOfReach(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '다운로드 $count개가 목록에 남아 있습니다. 지금은 폴더에 접근할 수 없습니다.',
    );
    return '$_temp0';
  }

  @override
  String libraryStayRefused(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '다운로드 $count개를 삭제하지 못해 목록에 남겨 두었습니다.',
    );
    return '$_temp0';
  }

  @override
  String get libraryRemoveLater => '아직 제거할 수 없습니다. 잠시 후 다시 시도해 주세요.';

  @override
  String get libraryDeleted => '삭제됨';

  @override
  String get libraryCancelDownload => '다운로드 중단';

  @override
  String get libraryCancelQuestion => '이 다운로드를 중단하시겠습니까?';

  @override
  String libraryCancelBody(String size) {
    return '지금까지 받은 $size 분량이 삭제됩니다.';
  }

  @override
  String get libraryDownloadFailed => '다운로드 실패';

  @override
  String libraryStartFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '다운로드 $count개를 시작하지 못했습니다. 다시 시도해 주세요.',
      one: '다운로드를 시작하지 못했습니다. 다시 시도해 주세요.',
    );
    return '$_temp0';
  }

  @override
  String get libraryQueuedHint => '다른 다운로드가 끝나면 시작됩니다.';

  @override
  String get libraryWaits => '자동으로 계속됩니다.';

  @override
  String get libraryWaitsNetwork => '연결이 없습니다. 자동으로 계속됩니다.';

  @override
  String get libraryWaitsBusy => '사이트가 혼잡합니다. 자동으로 계속됩니다.';

  @override
  String get libraryOnlyWhileOpen => 'SkyStream이 열려 있을 때만 다운로드됩니다.';

  @override
  String get libraryReasonTooLarge => '이 드라이브에는 4GB가 넘는 파일을 저장할 수 없습니다';

  @override
  String librarySpeedKb(String size) {
    return '${size}KB/s';
  }

  @override
  String librarySpeedMb(String size) {
    return '${size}MB/s';
  }

  @override
  String libraryTimeHours(String hours, String minutes) {
    return '$hours시간 $minutes분';
  }

  @override
  String libraryTimeMinutes(String minutes) {
    return '$minutes분';
  }

  @override
  String get libraryTimeSoon => '1분 미만';

  @override
  String get libraryPauseAll => '모두 일시 중지';

  @override
  String get libraryResumeAll => '모두 재개';

  @override
  String get libraryDownloadAgain => '다시 다운로드';

  @override
  String get libraryWaitingNetwork => '연결 없음';

  @override
  String get libraryWaitingBusy => '사이트 혼잡';

  @override
  String libraryTimeLeft(String time) {
    return '$time 남음';
  }

  @override
  String get playerReasonUnsupported => '이 기기에서 재생할 수 없는 유형의 소스';

  @override
  String get homePreviousSlide => '이전 슬라이드';

  @override
  String get homeNextSlide => '다음 슬라이드';

  @override
  String get bookmarkAdded => '즐겨찾기에 추가했습니다';

  @override
  String syncedRemoved(String title) {
    return 'Trakt에서 \"$title\" 제거됨';
  }

  @override
  String get exploreSource => '\"탐색\" 콘텐츠';

  @override
  String get exploreSourceMovies => '영화·드라마';

  @override
  String get exploreSourceMoviesFrom => 'TMDB의 영화와 드라마';

  @override
  String get exploreSourceAnimeFrom => 'AniList의 애니메이션';

  @override
  String exploreSourceNamed(String source) {
    return '\"탐색\" 콘텐츠: $source';
  }

  @override
  String get exploreFilterOn => '필터 적용됨';

  @override
  String get searchProvidersNone => '일치하는 제공자가 없습니다';

  @override
  String get homeRefresh => '새로고침';

  @override
  String get exploreHeroFailed => '작품을 불러오지 못했습니다';

  @override
  String get exploreNothingMatches => '필터와 일치하는 작품이 없습니다';

  @override
  String get exploreNothingHere => '지금은 표시할 작품이 없습니다';

  @override
  String get settingsGroupAccounts => '계정 및 네트워크';

  @override
  String get settingsLinkElsewhere => '휴대전화나 컴퓨터에서 이 주소를 여세요';

  @override
  String get settingsLinkNotOpened => '이 주소를 열지 못했습니다';

  @override
  String libraryEpisodeVoice(String episode, String voice) {
    return '$episode ($voice)';
  }

  @override
  String titleEpisodeNumber(int number) {
    return '$number화';
  }

  @override
  String get titleEpisodeNoName => '에피소드';

  @override
  String titleEpisodesInRange(String range) {
    return '$range화';
  }

  @override
  String titleSpokenRating(String score) {
    return '평점 $score점';
  }

  @override
  String titleSpokenMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count분',
    );
    return '$_temp0';
  }

  @override
  String titleSpokenMinutesLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count분 남음',
    );
    return '$_temp0';
  }

  @override
  String titlePlayerNotInstalled(String player) {
    return '$player 앱이 설치되어 있지 않아 내장 플레이어로 재생했습니다.';
  }

  @override
  String titlePlayerFailed(String player) {
    return '$player 앱에서 열지 못해 내장 플레이어로 재생했습니다.';
  }

  @override
  String titlePlayerMayFail(String player) {
    return '$player 앱에서는 재생되지 않을 수 있습니다.';
  }

  @override
  String get sourcesRefresh => '새로고침';

  @override
  String get sourcesDetails => '자세히';

  @override
  String get sourcesDetailsHide => '숨기기';

  @override
  String sourcesStatusAddons(int count) {
    return '애드온 상태 · $count개';
  }

  @override
  String sourcesStatusScrapers(int count) {
    return 'Nuvio 스크레이퍼 · $count개';
  }

  @override
  String sourcesStatusBoth(int count) {
    return '애드온 및 스크레이퍼 · $count개';
  }

  @override
  String sourcesTriedIds(String ids) {
    return '시도한 ID: $ids';
  }

  @override
  String get sourcesCopy => '복사';

  @override
  String get sourcesCopied => '진단 정보를 복사했습니다';

  @override
  String get sourcesWhy => '이유 보기';

  @override
  String get sourcesNoLink => '이 소스에는 사용할 수 있는 링크가 없습니다.';

  @override
  String sourcesOpenFailed(String name) {
    return '$name 소스를 열지 못했습니다.';
  }

  @override
  String get seasonSpecials => '특별편';

  @override
  String get libraryNoticeRunning => '다운로드 중';

  @override
  String get libraryNoticeFinished => '다운로드 완료';

  @override
  String get libraryNoticeStopped => '중단됨. 계속하려면 SkyStream을 여세요.';

  @override
  String playerNameAndState(String name, String state) {
    return '$name: $state';
  }

  @override
  String get watchParty => '워치파티';

  @override
  String get partyStart => '워치파티 시작';

  @override
  String get partyAbout =>
      '각자 자신의 확장 프로그램으로 재생합니다. 재생 위치와 일시 중지, 채팅은 모두가 함께합니다.';

  @override
  String get partyCode => '참여 코드';

  @override
  String get partyShare => '공유';

  @override
  String partyInvitation(String title, String code) {
    return 'SkyStream에서 \"$title\" 같이 봐요. 설정을 열고 \"코드로 참여\"를 선택한 다음 $code 코드를 입력해 주세요.';
  }

  @override
  String get partyHere => '현재 참여자';

  @override
  String get partyInvite => '초대';

  @override
  String get partyChat => '채팅';

  @override
  String partyYou(String name) {
    return '$name (나)';
  }

  @override
  String get partyGuest => '게스트';

  @override
  String get partyHost => '호스트';

  @override
  String get partyReady => '준비됨';

  @override
  String get partyLooking => '소스 찾는 중';

  @override
  String get partyNoSource => '소스를 찾을 수 없음';

  @override
  String get partyAway => '자리 비움';

  @override
  String get partyTogether => '함께 시작';

  @override
  String get partyHostStarts => '호스트가 재생을 시작합니다.';

  @override
  String get partyComeBack => '동영상으로 돌아가기';

  @override
  String get partyMissing =>
      '확장 프로그램에서 이 작품을 찾지 못했습니다. 소스를 직접 선택하면 다른 사람들과 같은 위치에서 재생됩니다.';

  @override
  String get partyByHand => '소스를 선택하면 다른 사람들과 같은 위치에서 재생됩니다.';

  @override
  String get partyEveryone => '모두에게 일시 중지 허용';

  @override
  String get partyLeave => '워치파티 나가기';

  @override
  String get partyName => '내 이름';

  @override
  String get partyJoin => '코드로 참여';

  @override
  String get partyJoinLine => '다른 사람이 시작한 워치파티에 참여해 함께 시청';

  @override
  String get partyJoinNow => '참여';

  @override
  String get partyCodeWrong => '코드는 영문자와 숫자 8자리입니다.';

  @override
  String get partyConnecting => '연결 중…';

  @override
  String get partyAgain => '다시 연결하는 중…';

  @override
  String get partyNotThere => '이 코드를 사용하는 워치파티가 없습니다. 이미 종료되었을 수 있습니다.';

  @override
  String get partyFull => '이 워치파티는 정원이 찼습니다.';

  @override
  String get partyTooMany => '시도 횟수가 너무 많습니다. 1시간 후에 다시 시도해 주세요.';

  @override
  String get partyClosed => '지금은 워치파티를 이용할 수 없습니다. 나중에 다시 시도해 주세요.';

  @override
  String get partyOffline => '워치파티에 연결할 수 없습니다. 인터넷 연결을 확인하세요.';

  @override
  String get partyOver => '워치파티가 종료되었습니다.';

  @override
  String get partyMessage => '메시지';

  @override
  String get partySend => '보내기';

  @override
  String get partyNoMessages => '아직 메시지가 없습니다';

  @override
  String partyPaused(String name) {
    return '$name 님이 모두의 재생을 일시 중지했습니다';
  }

  @override
  String get partyYouPaused => '모두의 재생을 일시 중지했습니다';

  @override
  String partyWaitingFor(String name) {
    return '$name 님을 기다리는 중';
  }

  @override
  String partyWaitingForMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count명을 기다리는 중',
    );
    return '$_temp0';
  }

  @override
  String partyPeople(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count명 참여 중',
    );
    return '$_temp0';
  }

  @override
  String get partyOnlyHostPauses => '호스트만 일시 중지할 수 있습니다';

  @override
  String get partyOnlyHostJumps => '호스트만 구간을 이동할 수 있습니다';

  @override
  String get partyOnlyHostPicks => '호스트만 재생할 작품을 선택할 수 있습니다';

  @override
  String get partyGoesOn => '아직 워치파티에 참여 중입니다.';

  @override
  String partySwitch(String title) {
    return '$title 작품으로 전환';
  }

  @override
  String get partyNoSwitch => '지금은 다른 작품을 선택할 수 없습니다.';

  @override
  String playerOptionsSubtitles(String track) {
    return '옵션, 자막: $track';
  }

  @override
  String get playerSeekBar => '재생 바';

  @override
  String playerSpokenHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count시간',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count분',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count초',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenPlace(String time, String length) {
    return '$length 중 $time';
  }

  @override
  String get playerShowControls => '컨트롤 표시';

  @override
  String get playerNextEpisode => '다음 화';

  @override
  String playerNextEpisodeIn(int count) {
    return '$count초 후 다음 화';
  }

  @override
  String playerNextStartsAfter(int count) {
    return '$count초 후 자동으로 시작됩니다';
  }

  @override
  String playerNextSkips(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '애니 오리지널 에피소드 $count개를 건너뜁니다',
    );
    return '$_temp0';
  }

  @override
  String get settingsNotSavedUndone => '저장하지 못했습니다.';

  @override
  String get settingsPlayerLine => '제스처, 재생, 화질, 버튼';

  @override
  String get settingsPlayerGestures => '터치 제스처';

  @override
  String get settingsPlayerPlayback => '재생';

  @override
  String get settingsPlayerControls => '컨트롤';

  @override
  String get settingsMaximumVolume => '최대 음량';

  @override
  String settingsVolumeLouder(int percent) {
    return '$percent% · 원본보다 크게';
  }

  @override
  String settingsVolumeNoBoost(int percent) {
    return '$percent% · 증폭 없음';
  }

  @override
  String get settingsMaximumVolumeHelp =>
      '100%를 넘으면 녹음된 소리보다 크게 재생합니다. 조용한 영화는 더 잘 들리지만, 원래 소리가 큰 영화는 소리가 왜곡될 수 있습니다.';

  @override
  String get settingsQualityFilter => '화질 필터 모드';

  @override
  String get settingsQualityFilterAll => '모두 표시(정렬만)';

  @override
  String get settingsQualityFilterAllLine =>
      '소스가 화질 설정에 따라 정렬되며, 숨겨지는 소스는 없습니다.';

  @override
  String get settingsQualityFilterHideBelow => '설정한 화질보다 낮은 소스 숨기기';

  @override
  String get settingsQualityFilterHideBelowLine =>
      '설정한 화질 이상인 소스만 표시합니다. 해당하는 소스가 없으면 모든 소스를 표시합니다.';

  @override
  String get settingsQualityFilterHideAbove => '설정한 화질보다 높은 소스 숨기기';

  @override
  String get settingsQualityFilterHideAboveLine =>
      '설정한 화질 이하인 소스만 표시합니다(데이터 절약 모드). 해당하는 소스가 없으면 모든 소스를 표시합니다.';

  @override
  String get settingsQualityFilterNote =>
      '화질 설정(Wi-Fi/모바일 데이터)에서 선택한 화질이 이 필터의 기준이 됩니다.';

  @override
  String get settingsSubtitlesLine => '기본 설정, 크기, 색상, 위치';

  @override
  String get settingsSubtitlesAppearance => '모양';

  @override
  String get settingsSubtitlesPreview => '자막 미리보기';

  @override
  String get settingsNetworkLine => '보안 DNS(DoH), GitHub 프록시';

  @override
  String get settingsDnsLine => '앱 전체와 확장 프로그램에서 사이트 주소를 암호화된 연결로 조회합니다.';

  @override
  String settingsDnsSilent(String service) {
    return '$service · 응답이 없어 기기의 DNS를 사용합니다';
  }

  @override
  String get settingsDnsAddressNeeded => 'https://로 시작하는 주소를 입력하세요';

  @override
  String settingsDnsNoAnswer(String host) {
    return '$host에서 응답이 없습니다.';
  }

  @override
  String settingsDnsNotDns(String host) {
    return '$host에서 응답했지만 보안 DNS(DoH) 서버가 아닙니다.';
  }

  @override
  String settingsDnsRefused(String host) {
    return '$host에서 이 앱의 요청을 거부합니다.';
  }

  @override
  String settingsDnsBlocksAds(String host) {
    return '$host · 광고 차단';
  }

  @override
  String get settingsSaveAnyway => '그래도 저장';

  @override
  String get libraryFolder => '다운로드 위치';

  @override
  String get libraryFolderUsual => '이 기기의 다운로드 폴더';

  @override
  String get libraryFolderOther => '다른 폴더';

  @override
  String get libraryFolderOtherHint => '카드, 드라이브 또는 다른 위치';

  @override
  String get libraryFolderNote =>
      '선택한 위치의 Skystream 폴더에 동영상이 저장됩니다. 이미 다운로드한 파일은 원래 위치에 그대로 있습니다.';

  @override
  String get libraryFolderTrying => '앱에서 이 위치에 저장할 수 있는지 확인하는 중…';

  @override
  String get libraryFolderFull => '이 폴더에는 남은 공간이 없습니다.';

  @override
  String get libraryFolderNotAllowed =>
      '앱에 이 위치에 저장할 권한이 없습니다. 기기 설정에서 변경할 수 있습니다.';

  @override
  String get libraryFolderUnwritable => '앱에서 이 폴더에 저장할 수 없습니다. 다른 폴더를 선택하세요.';

  @override
  String get libraryFolderGone =>
      '폴더에 접근할 수 없습니다. 드라이브나 카드가 아직 연결되어 있는지 확인하세요.';

  @override
  String get libraryFolderNoWindow => '이 기기에서는 폴더를 선택할 수 없습니다.';

  @override
  String get libraryParallel => '동시 다운로드';

  @override
  String libraryParallelCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '한 번에 $count개',
    );
    return '$_temp0';
  }

  @override
  String get libraryConnections => '다운로드당 연결 수';

  @override
  String libraryConnectionsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '연결 $count개',
    );
    return '$_temp0';
  }

  @override
  String get libraryConnectionsNote =>
      '연결이 많을수록 빨라질 수 있습니다. 일부 사이트는 하나만 허용합니다.';

  @override
  String get searchMoviesAndShows => '영화·드라마';

  @override
  String searchIn(String what) {
    return '검색 범위: $what';
  }

  @override
  String searchStatusProviders(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '제공자 $count개',
    );
    return '$_temp0';
  }

  @override
  String searchStatusAnswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count개 응답함',
    );
    return '$_temp0';
  }

  @override
  String searchStatusAllAnswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '모두 응답함',
      one: '응답함',
    );
    return '$_temp0';
  }

  @override
  String searchStatusFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count개 실패',
    );
    return '$_temp0';
  }

  @override
  String searchStatusSiteChecks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count개 로봇 인증 대기',
    );
    return '$_temp0';
  }

  @override
  String get searchOneSearching => '검색 중…';

  @override
  String get searchOneSiteCheck => '로봇 인증 대기 중';

  @override
  String searchOneSoFar(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '지금까지 결과 $count개',
    );
    return '$_temp0';
  }

  @override
  String get gridAddonGone => '이 애드온은 꺼져 있거나 더 이상 설치되어 있지 않습니다';

  @override
  String get gridManageAddons => '애드온 관리';

  @override
  String get exploreSourceStremioFrom => '내 애드온의 카탈로그';

  @override
  String get exploreStremio => 'Stremio 탐색';

  @override
  String exploreAddonCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '애드온 $count개',
    );
    return '$_temp0';
  }

  @override
  String exploreCatalogCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '카탈로그 $count개',
    );
    return '$_temp0';
  }

  @override
  String get exploreNoStreams =>
      '아직 소스를 제공하는 애드온이 없습니다. 재생하려면 소스를 제공하는 애드온을 설치하세요.';

  @override
  String get exploreNoAddons => '아직 애드온이 없습니다';

  @override
  String get exploreNoAddonsHint =>
      '카탈로그를 보려면 Cinemeta를 설치한 다음 소스를 제공하는 애드온을 설치하세요.';

  @override
  String get exploreNoCatalogs => '둘러볼 카탈로그가 없습니다';

  @override
  String get exploreNoCatalogsHint => '설치된 애드온에는 카탈로그가 없습니다. Cinemeta에는 있습니다.';

  @override
  String get exploreCatalogsEmpty => '지금은 카탈로그가 비어 있습니다';

  @override
  String get exploreSearchNone => '결과를 찾을 수 없습니다';

  @override
  String get exploreSearchNoneHint => '다른 제목으로 검색하거나 맞춤법을 확인하세요.';

  @override
  String homeCheckRunning(String site) {
    return '$site 로봇 인증 자동 진행 중…';
  }

  @override
  String get playerPlaysFromStartOnly => '이 소스는 구간 이동을 할 수 없습니다. 처음부터만 재생됩니다.';

  @override
  String get playerMinuteMissing => '이 동영상은 약 1분 분량이 빠져 있습니다.';

  @override
  String get playerSubtitlesNotLoaded => '이 자막을 불러오지 못했습니다.';

  @override
  String get playerAudioNotPlayable => '이 오디오 트랙은 재생할 수 없습니다.';

  @override
  String get playerReasonUndecodable => '이 기기에서 재생할 수 없는 동영상 형식';

  @override
  String get settingsDefaultPlayerNote =>
      '다른 플레이어는 미리 설치되어 있어야 합니다. 다른 플레이어에서 시청한 내용은 시청 기록에 추가되지 않습니다.';

  @override
  String get settingsLinkQrCode => '이 주소의 QR 코드';

  @override
  String get accountSubtitleServices => '자막 서비스';

  @override
  String get accountBuiltIn => '계정 없이 사용 가능';

  @override
  String get accountOwnKey => '직접 등록한 API 키';

  @override
  String get accountKeySaved => 'API 키 저장됨';

  @override
  String get accountNotSet => '설정되지 않음';

  @override
  String accountSignedInAs(String name) {
    return '$name 계정으로 로그인됨';
  }

  @override
  String accountSetUp(String service) {
    return '$service 설정을 마쳤습니다.';
  }

  @override
  String get accountKeyOptional => 'API 키(선택 사항)';

  @override
  String get accountKeyNeeded => 'API 키를 입력하세요.';

  @override
  String get accountBothOrNeither => '사용자 이름과 비밀번호를 모두 입력하거나 모두 비워 두세요.';

  @override
  String get accountShowPassword => '비밀번호 표시';

  @override
  String get accountCreate => '계정 만들기';

  @override
  String get accountGetKey => '키 발급받기';

  @override
  String get accountSubDlFetch => '또는 로그인해서 키를 가져올 수 있습니다. 비밀번호는 저장되지 않습니다.';

  @override
  String accountKeyUnknown(String service) {
    return '$service에서 인식하지 못하는 키입니다. 계정에서 다시 복사하세요.';
  }

  @override
  String accountSignInRefused(String service) {
    return '$service에서 이 사용자 이름이나 비밀번호를 인식하지 못합니다.';
  }

  @override
  String accountWithoutKey(String service) {
    return '이 $service 계정에는 아직 키가 없습니다. 웹사이트에서 키를 만드세요.';
  }

  @override
  String accountNoAnswer(String service) {
    return '$service에 연결할 수 없습니다. 인터넷 연결을 확인하세요.';
  }

  @override
  String accountPause(String service) {
    return '$service에서 요청을 잠시 제한했습니다. 나중에 다시 시도해 주세요.';
  }

  @override
  String accountPauseMinutes(String service, int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: '$service에서 요청을 잠시 제한했습니다. $minutes분 후에 다시 시도해 주세요.',
    );
    return '$_temp0';
  }

  @override
  String accountBlocked(String service) {
    return '$service에서 데이터 대신 웹페이지를 보냈습니다. 네트워크나 로봇 인증 때문에 차단되었을 수 있습니다. 다른 네트워크에서 시도해 보세요.';
  }

  @override
  String accountBlockedTryDns(String service) {
    return '$service에서 데이터 대신 웹페이지를 보냈습니다. 네트워크나 로봇 인증 때문에 차단되었을 수 있습니다. 다른 네트워크에서 시도하거나 설정 › 네트워크에서 보안 DNS(DoH)를 켜 보세요.';
  }

  @override
  String accountUnreadable(String service) {
    return '$service에서 보낸 응답을 SkyStream이 이해할 수 없습니다.';
  }

  @override
  String get accountUnprotected =>
      '이 컴퓨터의 보안 저장공간에 SkyStream의 로그인 정보를 저장할 수 없습니다. 로그인 정보는 앱의 설정 파일에 보관되며, 다른 프로그램에서도 읽을 수 있습니다.';

  @override
  String get settingsIntegrations => '연동 및 메타데이터';

  @override
  String get settingsIntegrationsLine => 'TMDB 키, 건너뛰기 버튼';

  @override
  String get settingsMetadata => '메타데이터';

  @override
  String get settingsSkipping => '건너뛰기 버튼';

  @override
  String get settingsAnimeSkip => 'AnimeSkip';

  @override
  String get settingsAnimeSkipLine => '애니메이션의 오프닝과 엔딩을 찾습니다 · 베타';

  @override
  String get settingsIntroDb => 'IntroDB';

  @override
  String get settingsIntroDbLine => '시리즈의 오프닝을 찾습니다 · 베타';

  @override
  String get accountTmdbKey => 'TMDB API 키';

  @override
  String get accountTmdbNuvio => 'Nuvio의 키 사용 중';

  @override
  String get accountTmdbMissing => '설정되지 않았습니다. \"탐색\"과 포스터에 필요합니다.';

  @override
  String get accountTmdbHelp =>
      '\"탐색\"의 영화와 드라마, 포스터, 설명은 TMDB에서 가져옵니다. 키는 무료로 발급받을 수 있습니다.';

  @override
  String get accountTmdbLongToken => 'TMDB의 긴 액세스 토큰입니다. 대신 더 짧은 API 키를 복사하세요.';

  @override
  String get accountTmdbEnter => 'TMDB 키 입력';

  @override
  String get accountNuvioTmdbKey => 'Nuvio의 TMDB 키 제거';

  @override
  String get accountNuvioTmdbKeyLine => '이전에 Nuvio 플러그인용으로 저장됨';

  @override
  String get accountNuvioTmdbRemove => 'Nuvio의 TMDB 키를 제거하시겠습니까?';

  @override
  String get accountNuvioTmdbRemoveBody =>
      '제거하면 Nuvio 플러그인도 앱의 다른 부분과 같은 키를 사용합니다.';

  @override
  String accountSignInEnded(String service) {
    return '$service 로그인이 만료되었습니다.';
  }

  @override
  String get accountSignInAgain => '설정 › 계정에서 다시 로그인하세요.';

  @override
  String get accountTrakt => 'Trakt';

  @override
  String get accountSimkl => 'Simkl';

  @override
  String get accountMyAnimeList => 'MyAnimeList';

  @override
  String get accountAniList => 'AniList';

  @override
  String get accountTracking => '시청 기록 동기화';

  @override
  String get accountSectionLine => '자막, 시청 기록 동기화, Debrid 등';

  @override
  String get accountConnected => '연동됨';

  @override
  String get accountNotConnected => '연동되지 않음';

  @override
  String get accountEnded => '로그인이 만료되었습니다. 다시 로그인하세요.';

  @override
  String get accountStuck =>
      'SkyStream에서 로그인 정보를 읽을 수 없습니다. 다시 시도하거나 다시 로그인하세요.';

  @override
  String get accountStuckKeyring =>
      'SkyStream에서 로그인 정보를 읽을 수 없습니다. 키링의 잠금을 해제하거나 다시 로그인하세요.';

  @override
  String accountConnect(String service) {
    return '$service 연동';
  }

  @override
  String accountCodeHelpOpen(String service) {
    return '$service 페이지를 열어 SkyStream을 허용하세요. 코드는 자동으로 입력됩니다.';
  }

  @override
  String get accountCodeHelpScan => '또는 휴대전화로 QR 코드를 스캔하세요.';

  @override
  String get accountCodeHelpTv =>
      '휴대전화로 QR 코드를 스캔하거나 아무 기기에서나 이 주소를 열어 코드를 입력하세요. 그런 다음 SkyStream을 허용하세요.';

  @override
  String accountCodeOpen(String site) {
    return '$site 열기';
  }

  @override
  String get accountCodeCopy => '코드 복사';

  @override
  String get accountCodeAsking => '코드 요청 중…';

  @override
  String accountCodeWaiting(String service) {
    return '$service에서 허용하기를 기다리는 중…';
  }

  @override
  String accountCodeTrying(String service) {
    return '$service에 연결할 수 없습니다. 다시 시도하는 중…';
  }

  @override
  String accountCodeNoBrowser(String address) {
    return '브라우저가 열리지 않았습니다. 아무 기기에서나 $address 주소를 열어 코드를 입력하세요.';
  }

  @override
  String get accountCodeExpired => '코드가 만료되었습니다.';

  @override
  String get accountCodeNew => '새 코드 받기';

  @override
  String accountDeclined(String service) {
    return '$service 페이지에서 연동을 거부하셨습니다.';
  }

  @override
  String accountReadOnly(String service) {
    return '$service에서 읽기 권한만 허용되어 아무것도 보낼 수 없습니다. SkyStream에 쓰기 권한도 허용하세요.';
  }

  @override
  String accountWrongApp(String service) {
    return '$service에서 이 버전의 SkyStream을 허용하지 않습니다. 업데이트하면 해결될 수 있습니다.';
  }

  @override
  String get accountNotKept => '이 기기에 로그인 정보를 저장하지 못해 연동되지 않았습니다.';

  @override
  String get accountNoOwnBrowser => 'SkyStream의 자체 브라우저를 시작할 수 없습니다.';

  @override
  String get accountNoOwnBrowserWindows =>
      'SkyStream의 자체 브라우저를 시작할 수 없습니다. Windows 10에서는 Microsoft의 WebView2 Runtime이 필요합니다.';

  @override
  String accountNotConnectedTitle(String service) {
    return '$service 연동에 실패했습니다';
  }

  @override
  String accountIsConnected(String service) {
    return '$service 연동이 완료되었습니다.';
  }

  @override
  String get accountDisconnect => '연동 해제';

  @override
  String accountDisconnectAsk(String service) {
    return '$service 연동을 해제하시겠습니까?';
  }

  @override
  String accountDisconnectBody(String service) {
    return '시청한 내용은 $service에 그대로 남습니다.';
  }

  @override
  String accountDisconnectWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '아직 전송되지 않은 시청 기록 $count개는 사라집니다.',
    );
    return '$_temp0';
  }

  @override
  String accountEndedTitle(String service) {
    return '$service 로그인이 만료되었습니다';
  }

  @override
  String accountStuckTitle(String service) {
    return 'SkyStream에서 $service 로그인 정보를 읽을 수 없습니다';
  }

  @override
  String accountRenewBody(String service) {
    return '시청한 내용을 계속 동기화하려면 다시 로그인하세요. 연동을 해제해도 시청한 내용은 $service에 그대로 남습니다.';
  }

  @override
  String accountRenewWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '시청 기록 $count개가 아직 전송되지 않았습니다. 연동을 해제하면 이 기록은 사라집니다.',
    );
    return '$_temp0';
  }

  @override
  String get accountRenew => '다시 로그인';

  @override
  String get playerTooHeavy => '이 기기에서 재생하기에는 너무 무거운 동영상입니다.';

  @override
  String playerTooHeavyLighter(String options, String tab) {
    return '이 기기에서 재생하기에는 너무 무거운 동영상입니다. 더 가볍게 재생: $options › $tab';
  }

  @override
  String get playerReasonNotSafe => '연결이 안전하지 않으니 기기의 날짜와 시간을 확인하세요';

  @override
  String get playerReasonLinkGone => '링크가 더 이상 작동하지 않음';

  @override
  String get playerPanelSourceSoftware => '소프트웨어로 디코딩됨';

  @override
  String get playerPanelSourceChecked => '로봇 인증 통과';

  @override
  String get playerPanelAudioUnread => '오디오 트랙을 읽지 못했습니다';

  @override
  String get playerPanelAudioDelayKept => '이 작품에 계속 적용됨';

  @override
  String get playerPanelTrackForced => '강제';

  @override
  String get playerPanelTrackSdh => 'SDH';

  @override
  String get playerPanelTrackCommentary => '코멘터리';

  @override
  String get playerPanelSubtitleFailed => '불러오지 못함 · 재시도';

  @override
  String get playerPanelSubtitleUnread => '자막을 읽지 못했습니다';

  @override
  String get playerPanelSubtitleNoEpisode => '이 에피소드는 파일에 없습니다';

  @override
  String get playerPanelSubtitleNoPicker => '이 기기에는 파일을 선택할 수 있는 앱이 없습니다';

  @override
  String get playerPanelSubtitleSecond => '보조 자막';

  @override
  String get playerSearchAllLanguages => '모든 언어';

  @override
  String get playerStyleStyled => '스타일이 지정된 자막';

  @override
  String get playerStyleAsMade => '원래 스타일';

  @override
  String get playerStyleMine => '내 스타일';

  @override
  String get playerStatsEngine => '엔진';

  @override
  String get playerStatsPicture => '화면';

  @override
  String get playerStatsVideo => '비디오';

  @override
  String get playerStatsHardware => '하드웨어';

  @override
  String get playerStatsSoftware => '소프트웨어';

  @override
  String get playerStatsBuffer => '버퍼';

  @override
  String get playerStatsDropped => '프레임 드롭';

  @override
  String get playerStatsRow => '재생 통계';

  @override
  String get playerStatsRowLine => '재생 화면에 디코더, 비트레이트, 버퍼, 프레임 드롭을 표시합니다';

  @override
  String get playerSeekPicturesRow => '재생 바 미리보기';

  @override
  String get playerSubtitleLanguageAuto => '앱 언어, 그 언어의 자막이 없으면 영어';

  @override
  String playerStartupTrying(String source) {
    return '$source 시도 중';
  }

  @override
  String get playerStartupChecking => '소스 확인 중…';

  @override
  String get playerStartupHeld => '소스를 선택하세요';

  @override
  String get playerStartupChooseFile => '파일을 선택하세요';

  @override
  String playerStartupFiles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '파일 $count개',
    );
    return '$_temp0';
  }

  @override
  String get playerStartupTryAgain => '재시도';

  @override
  String get playerStartupElsewhere => '다른 플레이어에서 열기';

  @override
  String playerStartupElsewhereIn(String player) {
    return '$player에서 열기';
  }

  @override
  String playerStartupElsewhereLost(String player, String headers) {
    return '$player 앱은 이 소스에 필요할 수 있는 $headers 헤더를 보낼 수 없습니다.';
  }

  @override
  String playerStartupElsewhereOver(String player) {
    return '$player 앱에서는 처음부터 재생됩니다.';
  }

  @override
  String playerStartupElsewhereMissing(String player) {
    return '$player 앱이 이 기기에 없습니다.';
  }

  @override
  String playerStartupElsewhereFailed(String player) {
    return '$player 앱에서 링크를 열지 못했습니다.';
  }

  @override
  String get nuvioSearchForStreams => '소스 검색';

  @override
  String get stremioSearchAddons => 'Stremio 애드온에서 검색';

  @override
  String sourcesDebridSending(String service) {
    return '$service에 마그넷 보내는 중…';
  }

  @override
  String get sourcesDebridReading => '토렌트 내용 읽는 중…';

  @override
  String sourcesDebridPreparing(String service) {
    return '$service: 준비 중…';
  }

  @override
  String sourcesDebridFetching(String service, int percent) {
    return '$service: 다운로드 중 $percent%';
  }

  @override
  String get sourcesDebridUnlocking => '직접 링크 만드는 중…';

  @override
  String get titleForgetFailed => '기록에서 이 작품을 삭제하지 못했습니다';

  @override
  String get titleStillLoading => '아직 불러오는 중입니다. 평소보다 오래 걸립니다.';

  @override
  String get titleOpening => '여는 중…';

  @override
  String get titleBookmarked => '즐겨찾기에 추가됨';

  @override
  String get titleNameCopied => '클립보드에 복사됨';

  @override
  String titleRuntimeShort(int count) {
    return '$count분';
  }

  @override
  String titleRuntimeHours(int hours) {
    return '$hours시간';
  }

  @override
  String titleRuntimeLong(int hours, int minutes) {
    return '$hours시간 $minutes분';
  }

  @override
  String titleEpisodeOfSeason(int number, int season) {
    return '시즌 $season $number화';
  }

  @override
  String get titleNextEpisode => '다음 화';

  @override
  String titleAirsIn(String episode) {
    return '$episode 방영까지';
  }

  @override
  String get titleAiringNow => '지금 방영 중';

  @override
  String titleDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days일',
    );
    return '$_temp0';
  }

  @override
  String titleHours(int hours) {
    return '$hours시간';
  }

  @override
  String get titleSortAscending => '에피소드 정렬, 오름차순';

  @override
  String get titleSortDescending => '에피소드 정렬, 내림차순';

  @override
  String titleSpokenRange(int from, int to) {
    return '$from화부터 $to화까지';
  }

  @override
  String titleChangeRange(String episodes) {
    return '$episodes, 범위 변경';
  }

  @override
  String titlePlaySpecial(String label, int episode) {
    return '특별편 $episode $label';
  }

  @override
  String titleSpecialNumber(int episode) {
    return '특별편 $episode';
  }

  @override
  String get titleMarkWatched => '시청 완료로 표시';

  @override
  String get titleMarkUnwatched => '시청 안 함으로 표시';

  @override
  String get titleMarkUpTo => '이번 화까지 시청 완료로 표시';

  @override
  String titleMarkedWatched(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '에피소드 $countString개 시청 완료로 표시됨',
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
      other: '에피소드 $countString개 시청 안 함으로 표시됨',
    );
    return '$_temp0';
  }

  @override
  String titleUndoMarks(String what) {
    return '실행 취소: $what';
  }

  @override
  String titleUndoIsAbove(String what) {
    return '$what. 실행 취소 버튼은 에피소드 위에 있습니다.';
  }

  @override
  String get titleMarksUndone => '실행 취소됨';

  @override
  String get titleUndoFailed => '실행을 취소하지 못했습니다. 다시 시도해 주세요.';

  @override
  String titleMarkNoSeason(String season) {
    return '$season 정보를 불러오지 못했습니다. 시청 상태는 변경되지 않았습니다.';
  }

  @override
  String get titleMarksNotSaved => '저장하지 못했습니다. 시청 상태는 변경되지 않았습니다.';

  @override
  String titleLoadingSeason(String season) {
    return '$season 불러오는 중…';
  }

  @override
  String get titleSelectEpisodes => '여러 에피소드 선택';

  @override
  String get titleSelectThis => '선택';

  @override
  String titleSelectedCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString개 선택됨';
  }

  @override
  String get titleSelectAll => '모두 선택';

  @override
  String titleSelectWhole(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '전체 $countString개';
  }

  @override
  String get titleSelectSeasons => '모든 시즌';

  @override
  String get titleStopSelecting => '선택 종료';

  @override
  String get titleUnwatched => '시청 안 함';

  @override
  String titleSelectNoSeason(String season) {
    return '$season 정보를 불러오지 못했습니다. 추가로 선택된 에피소드가 없습니다.';
  }

  @override
  String get titleFiller => '애니 오리지널';

  @override
  String get titleRecap => '총집편';

  @override
  String get titleSkipFiller => '애니 오리지널 에피소드 건너뛰기';

  @override
  String get titleSkipFillerLine => '애니 오리지널과 총집편';

  @override
  String get titleCast => '출연진';

  @override
  String titleCastVoice(String name) {
    return '성우: $name';
  }

  @override
  String get titleTrailers => '예고편 및 부가 영상';

  @override
  String get titleTrailer => '예고편';

  @override
  String titleTrailerNumber(int number) {
    return '예고편 $number';
  }

  @override
  String titleSourcesHaving(int having, int asked) {
    String _temp0 = intl.Intl.pluralLogic(
      asked,
      locale: localeName,
      other: '제공자 $asked개',
    );
    return '$_temp0 중 $having개';
  }

  @override
  String titleSourcesSearched(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '제공자 $count개에서 검색함',
    );
    return '$_temp0';
  }

  @override
  String titleSourcesUnanswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '제공자 $count개가 응답하지 않았습니다',
    );
    return '$_temp0';
  }

  @override
  String get titleSourcesSearching => '제공자에서 검색 중';

  @override
  String get titleMoreLikeThis => '비슷한 작품';

  @override
  String get nuvioChooseEpisode => '에피소드 선택';

  @override
  String nuvioScraperCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '스크레이퍼 $count개',
    );
    return '$_temp0';
  }

  @override
  String stremioSearchAddonsForEpisode(int season, int episode) {
    return '애드온에서 검색: S$season E$episode';
  }

  @override
  String stremioAddonCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '애드온 $count개',
    );
    return '$_temp0';
  }

  @override
  String sourcesCountNotSaved(int count, int others) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '소스 $count개',
    );
    return '$_temp0, $others개 저장 불가';
  }

  @override
  String get titleTorrentsStay => '이 기기에서는 토렌트가 내장 플레이어에서 재생됩니다.';

  @override
  String titleTorrentRefused(String player) {
    return '$player 앱을 사용하는 동안 SkyStream이 백그라운드에서 실행되는 것을 시스템에서 허용하지 않아 내장 플레이어에서 열었습니다.';
  }

  @override
  String titleTorrentUnclear(String player) {
    return '이 토렌트에는 동영상이 여러 개 있지만 $player 앱에서는 고를 수 없어 내장 플레이어에서 열었습니다.';
  }

  @override
  String get sourcesByHand => '직접 검색';

  @override
  String get sourcesByHandHelp =>
      '제목이나 TMDB ID를 입력하세요. Nuvio 스크레이퍼에서만 다시 검색합니다.';

  @override
  String get sourcesByHandField => '제목 또는 TMDB ID';

  @override
  String get sourcesByHandNeedsKey => 'TMDB 키가 없으면 tmdb:603 같은 ID만 사용할 수 있습니다.';

  @override
  String get sourcesByHandImdbNeedsKey =>
      'IMDb ID를 사용하려면 TMDB 키가 필요합니다. TMDB ID는 키 없이도 사용할 수 있습니다.';

  @override
  String get sourcesByHandIsFilm => '입력한 주소는 영화의 주소이지만, 이 작품은 시리즈입니다.';

  @override
  String get sourcesByHandIsSeries => '입력한 주소는 시리즈의 주소이지만, 이 작품은 영화입니다.';

  @override
  String get sourcesByHandFailed =>
      'TMDB에서 제목을 조회하지 못했습니다. ID는 그대로 사용할 수 있습니다.';

  @override
  String sourcesByHandId(String id) {
    return 'TMDB ID $id';
  }

  @override
  String get sourcesByHandReset => '초기화';

  @override
  String sourcesSearchingFor(String title) {
    return '검색 중: $title';
  }

  @override
  String get titleFindStreams => '소스 목록 보기';

  @override
  String get titleDirectLinks => '추가 소스';

  @override
  String get titleDirectFromScrapers => 'TMDB ID로 찾은 소스를 추천순으로 표시합니다.';

  @override
  String get titleDirectFromAddons => '내 애드온에서 찾은 소스를 추천순으로 표시합니다.';

  @override
  String get titleDirectFromBoth => '내 애드온과 스크레이퍼에서 찾은 소스를 추천순으로 표시합니다.';

  @override
  String get titleStreamsFromAddons => '켜져 있는 애드온의 소스';

  @override
  String get titleNoAddonHasIt => '이 작품의 소스를 제공하는 애드온이 없습니다.';

  @override
  String get titleNoDirectNotLinked =>
      '이 애니메이션은 TMDB에 연결되어 있지 않아 소스를 더 찾을 수 없습니다.';

  @override
  String get titleNoDirectNeedsKey => '앱에 TMDB 키가 없어 소스를 더 찾을 수 없습니다.';

  @override
  String get titleNoDirectKeyRefused => 'TMDB에서 키를 거부해 소스를 더 찾을 수 없습니다.';

  @override
  String get titleNoDirectUnreachable => 'TMDB에 연결할 수 없어 소스를 더 찾을 수 없습니다.';

  @override
  String get titleDetailRelease => '공개 시기';

  @override
  String get titleDetailAwards => '수상';

  @override
  String get titleDetailAddon => '애드온';

  @override
  String get titleDetailImdbId => 'IMDb ID';

  @override
  String get titleStatusRumored => '루머';

  @override
  String get titleStatusPlanned => '제작 예정';

  @override
  String get titleStatusInProduction => '제작 중';

  @override
  String get titleStatusPostProduction => '후반 작업 중';

  @override
  String get titleStatusReleased => '개봉됨';

  @override
  String get titleStatusReturning => '방영 중';

  @override
  String get titleStatusEnded => '종영';

  @override
  String get titleStatusPilot => '파일럿';

  @override
  String get titleStatusNotReleased => '공개 전';

  @override
  String get titleStatusOnHiatus => '휴방 중';

  @override
  String titleCreditDirector(String names) {
    return '감독: $names';
  }

  @override
  String titleCreditCreator(String names) {
    return '제작자: $names';
  }

  @override
  String titleCreditWriter(String names) {
    return '각본: $names';
  }

  @override
  String titleNamesAndOthers(String names, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$names 외 $count명',
    );
    return '$_temp0';
  }

  @override
  String get downloadIsQueued => '다운로드 순서 대기 중';

  @override
  String get downloadIsStarting => '다운로드 시작 중';

  @override
  String downloadIsRunning(String percent) {
    return '다운로드 중 $percent';
  }

  @override
  String get downloadIsPaused => '다운로드 일시 중지됨';

  @override
  String get downloadIsWaiting => '다운로드 대기 중';

  @override
  String downloadPercentSpoken(int percent) {
    final intl.NumberFormat percentNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String percentString = percentNumberFormat.format(percent);

    return '$percentString퍼센트';
  }

  @override
  String get titleDetailWriter => '각본';

  @override
  String get titleProduction => '제작사';

  @override
  String titleTagline(String tagline) {
    return '“$tagline”';
  }

  @override
  String get titleSelectSource => '소스 선택';

  @override
  String get titleDownloadChecking => '확인 중…';

  @override
  String get titleDownloadSizeUnknown => '크기 알 수 없음';

  @override
  String get titleDownloadToUsual => '다운로드 폴더에 저장됩니다';

  @override
  String titleDownloadToFolder(String folder) {
    return '$folder 폴더에 저장됩니다';
  }

  @override
  String get titleDownloadToApp => 'SkyStream 자체 폴더에 저장됩니다';

  @override
  String get titleDownloadNone => '저장할 수 있는 소스가 없습니다.';

  @override
  String get titleDownloadBegun => '다운로드 시작됨';

  @override
  String titleDownloadMore(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '이후 에피소드 $countString개도 각각 비슷한 소스에서 저장합니다',
      one: '이후 에피소드 $countString개도 비슷한 소스에서 저장합니다',
    );
    return '$_temp0';
  }

  @override
  String titleDownloadFirstOf(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '저장할 $countString개 중 첫 번째';
  }

  @override
  String titleDownloadsBegun(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '에피소드 $countString개 다운로드 중',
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

    return '에피소드 $totalString개 중 $countString개만 다운로드에 추가했습니다.';
  }

  @override
  String get titleDownloadOpenSettings => '기기 설정 열기';

  @override
  String get titleNoEpisodesNotLinked =>
      '이 애니메이션은 TMDB에 연결되어 있지 않아 에피소드를 표시할 수 없습니다.';

  @override
  String get titleNoEpisodesNeedsKey => '앱에 TMDB 키가 없어 에피소드를 표시할 수 없습니다.';

  @override
  String get titleNoEpisodesKeyRefused => 'TMDB에서 키를 거부해 에피소드를 표시할 수 없습니다.';

  @override
  String get titleNoEpisodesUnreachable => 'TMDB에 연결할 수 없어 에피소드를 표시할 수 없습니다.';

  @override
  String get titleCopyOutOfReach =>
      '다운로드한 파일에 접근할 수 없습니다. 카드나 드라이브가 연결되어 있는지 확인하세요.';

  @override
  String get titleSelectEpisode => '에피소드 선택';

  @override
  String get playerReasonLinkNotRenewed => '링크가 만료되었고 새로 받지 못함';

  @override
  String get extFilesMissing => '파일이 없습니다';

  @override
  String get extFaultEmpty => '주소나 코드를 입력하세요';

  @override
  String get extFaultEmptyAddress => '주소를 입력하세요';

  @override
  String get extFaultBadAddress => '웹 주소도 코드도 아닙니다';

  @override
  String get extFaultNoAddress => '웹 주소가 아닙니다';

  @override
  String get extFaultUnknownCode => '이 코드에 해당하는 저장소가 없습니다. 코드를 다시 확인하세요.';

  @override
  String get extFaultCodeServiceBusy =>
      '코드를 확인하는 서비스가 혼잡합니다. 1분 후에 다시 시도하거나 저장소 주소를 직접 입력하세요.';

  @override
  String extFaultWebPage(String what) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': '이 주소는 웹페이지로 연결됩니다. 애드온 주소는 파일로 연결되며, 보통 manifest.json 파일입니다.',
      'other': '이 주소는 웹페이지로 연결됩니다. 저장소 주소는 파일로 연결되며, 보통 .json으로 끝납니다.',
    });
    return '$_temp0';
  }

  @override
  String extFaultNotARepository(String what) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': '이 주소에 파일이 있지만 애드온이 아닙니다',
      'other': '이 주소에 파일이 있지만 저장소가 아닙니다',
    });
    return '$_temp0';
  }

  @override
  String get extFaultBroken => '파일이 손상되어 읽을 수 없습니다. 저장소 소유자만 고칠 수 있습니다.';

  @override
  String get extFaultChangedKind => '이 주소의 내용이 이전과 다릅니다. 제거한 후 다시 추가하세요.';

  @override
  String get extFollowAgain =>
      '이 주소에는 이제 저장소 목록이 아니라 저장소 하나만 있습니다. 구독을 취소한 후 다시 추가하세요.';

  @override
  String get extFaultEmptyList => '목록에 설치할 항목이 없습니다';

  @override
  String extFaultTooMany(String count) {
    return '목록의 항목이 앱에서 처리할 수 있는 수를 넘었습니다(최대 $count개)';
  }

  @override
  String extFaultNoHost(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host 사이트를 찾을 수 없습니다. 연결과 주소를 확인하세요.',
      'other': '이 주소를 찾을 수 없습니다. 주소와 연결을 확인하세요.',
    });
    return '$_temp0';
  }

  @override
  String extFaultNoConnection(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host에 연결하지 못했습니다. 연결을 확인하거나 나중에 다시 시도해 주세요.',
      'other': '연결하지 못했습니다. 연결을 확인하거나 나중에 다시 시도해 주세요.',
    });
    return '$_temp0';
  }

  @override
  String extFaultTimeout(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host에서 응답하는 데 너무 오래 걸립니다. 나중에 다시 시도해 주세요.',
      'other': '응답하는 데 너무 오래 걸립니다. 나중에 다시 시도해 주세요.',
    });
    return '$_temp0';
  }

  @override
  String extFaultInsecure(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host에 대한 연결이 안전하지 않습니다. 기기의 날짜와 시간을 확인하세요.',
      'other': '연결이 안전하지 않습니다. 기기의 날짜와 시간을 확인하세요.',
    });
    return '$_temp0';
  }

  @override
  String extFaultGithubProxy(String reason) {
    return '$reason GitHub가 차단된 곳이라면 \"GitHub 프록시\"를 켜세요.';
  }

  @override
  String get extFaultNotFound => '이 주소에는 아무것도 없습니다';

  @override
  String extFaultRefused(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host에서 이 앱의 요청을 거부합니다',
      'other': '이 앱의 요청을 거부합니다',
    });
    return '$_temp0';
  }

  @override
  String extFaultRateLimited(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host에서 요청을 잠시 제한했습니다. 몇 분 후에 다시 시도해 주세요.',
      'other': '요청이 잠시 제한되었습니다. 몇 분 후에 다시 시도해 주세요.',
    });
    return '$_temp0';
  }

  @override
  String extFaultServerError(String known, String host, String number) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '지금 $host에 문제가 있습니다(오류 $number). 나중에 다시 시도해 주세요.',
      'other': '지금 서버에 문제가 있습니다(오류 $number). 나중에 다시 시도해 주세요.',
    });
    return '$_temp0';
  }

  @override
  String extFaultTooLarge(String size) {
    return '너무 커서 불러올 수 없습니다(최대 $size)';
  }

  @override
  String get extFaultNoRoom => '저장소를 모두 합친 크기가 너무 큽니다. 먼저 하나를 제거하세요.';

  @override
  String get extFaultBadDownload => '다운로드한 파일이 손상되었습니다';

  @override
  String get extFaultWrongPlugin => '다운로드한 파일이 목록의 확장 프로그램과 달라 설치하지 않았습니다';

  @override
  String get extFaultNameClash => '설치된 확장 프로그램이 같은 폴더 이름을 사용하고 있습니다';

  @override
  String get extFaultReservedName => '이 앱에서 사용하는 이름이라 설치할 수 없습니다';

  @override
  String get extFaultNoSpace => '이 기기에 남은 공간이 없습니다';

  @override
  String get extFaultMemory => '이 기기에서 제공할 수 있는 것보다 많은 메모리가 필요합니다';

  @override
  String get extFaultHung => '두 번 응답을 멈췄습니다. 앱을 다시 시작하면 다시 시도합니다.';

  @override
  String get extFaultLoadFailed => '불러올 수 없습니다';

  @override
  String extFaultLoadFailedWhy(String words) {
    return '불러올 수 없습니다: $words';
  }

  @override
  String get playerPipRowOn => '앱에서 나가도 작은 창에서 동영상이 계속 재생됩니다';

  @override
  String get playerPictureInPicture => 'PiP 모드';

  @override
  String get playerInPictureInPicture => 'PiP 모드로 재생 중';

  @override
  String get playerBringPictureBack => '이 화면에서 재생';

  @override
  String playerSpokenLeft(String time, String length) {
    return '$length 중 $time 남음';
  }

  @override
  String get playerShowTimeLeft => '남은 시간 표시';

  @override
  String get playerShowTimePlayed => '재생된 시간 표시';

  @override
  String get playerAutoplayNextTitle => '다음 화 자동 재생';

  @override
  String get playerAutoplayNextOn => '에피소드가 끝나면 다음 화가 자동으로 시작됩니다';

  @override
  String get playerAutoplayNextOff => '다음 화를 제안만 하고 자동으로 시작하지 않습니다';

  @override
  String get settingsSkipFillerLine => '애니 오리지널 에피소드와 총집편을 건너뜁니다';

  @override
  String get playerBufferLength => '버퍼 길이';

  @override
  String playerBufferLengthUpTo(int minutes) {
    return '최대 $minutes분';
  }

  @override
  String get playerBufferLengthNote =>
      '버퍼가 길수록 연결이 불안정해도 끊기지 않고 재생됩니다. 다만 메모리 용량에 한계가 있어 화질이 좋을수록 담을 수 있는 시간이 짧아집니다.';

  @override
  String playerBufferLengthUpToHls(int minutes) {
    return '최대 $minutes분, HLS 동영상은 최대 2분';
  }

  @override
  String get playerDecoder => '디코더';

  @override
  String get playerDecoderAutoLine => '이 기기에 알맞은 방식';

  @override
  String get playerDecoderDeviceFirst => '기기 우선';

  @override
  String get playerDecoderDeviceFirstLine => '기기에서 디코딩할 수 없는 것은 앱에서 디코딩합니다';

  @override
  String get playerDecoderAppFirst => '앱 우선';

  @override
  String get playerDecoderAppFirstLine => '화면이 깨질 때 사용해 보세요. 전력을 더 많이 사용합니다';

  @override
  String get playerDecoderDeviceOnly => '기기만 사용';

  @override
  String get playerDecoderDeviceOnlyLine => '기기에서 디코딩할 수 없는 것은 재생되지 않습니다';

  @override
  String get playerDecoderAppSound => '영상은 기기, 소리는 앱';

  @override
  String get playerDecoderAppSoundLine => '소리가 나지 않거나 끊길 때 사용해 보세요';

  @override
  String get playerDecoderDeviceSound => '영상은 기기, 소리는 기기 우선';

  @override
  String get playerDecoderDeviceSoundLine => '기기에서 디코딩할 수 없는 소리만 앱에서 디코딩합니다';

  @override
  String get playerDecoderSwitchOn => '그래픽 카드로 동영상을 디코딩해 전력을 아낍니다';

  @override
  String get playerDecoderSwitchOff =>
      '프로세서로 동영상을 디코딩합니다. 화면이 깨질 때 도움이 될 수 있습니다';

  @override
  String get playerNightMode => '야간 사운드';

  @override
  String get playerNightModeLine => '작은 목소리는 키우고 큰 소리는 줄입니다';

  @override
  String get playerNightModeNotHls =>
      '작은 목소리는 키우고 큰 소리는 줄이지만, HLS 동영상에는 적용되지 않습니다';

  @override
  String get playerPassthrough => '오디오 패스스루';

  @override
  String get playerPassthroughAutoLine =>
      'TV나 리시버에서 재생할 수 있으면 Dolby 같은 원본 소리를 그대로 보냅니다';

  @override
  String get playerPassthroughOffLine =>
      '이 기기에서 소리를 디코딩합니다. 소리가 들리지 않을 때 사용해 보세요';

  @override
  String get playerPassthroughNightMode => '야간 사운드가 켜져 있으면 사용되지 않습니다';

  @override
  String get playerPassthroughAppSound => '앱에서 소리를 디코딩하면 사용되지 않습니다';

  @override
  String get playerAdvanced => '고급';

  @override
  String get playerToneMapping => '톤 매핑';

  @override
  String get playerToneMappingNote =>
      'HDR을 지원하지 않는 화면에 HDR 동영상을 표시하는 방식입니다. 영화가 너무 어둡거나 색이 옅으면 다른 방식을 사용해 보세요.';

  @override
  String get playerDeinterlace => '디인터레이싱';

  @override
  String get playerDeinterlaceNote => 'TV 녹화 영상에서 움직임이 있을 때 나타나는 가는 줄을 없앱니다.';

  @override
  String get playerBackgroundAudio => '백그라운드에서 계속 재생';

  @override
  String get playerBackgroundAudioLine => '다른 앱을 열거나 화면을 꺼도 동영상의 소리가 계속 들립니다';

  @override
  String get settingsCrashNotice => 'SkyStream이 비정상 종료되었습니다.';

  @override
  String settingsCrashNoticeWay(String settings, String section, String page) {
    return '보고서 저장: $settings › $section › $page';
  }

  @override
  String get settingsCrashNoticeShare => '보고서 공유';

  @override
  String get settingsCrashNoticeSave => '보고서 저장…';

  @override
  String get settingsResetAlso =>
      '다운로드는 유지되며, 시청 기록 동기화 서비스와 Debrid의 로그인 정보도 유지됩니다. 자막 계정과 직접 등록한 API 키는 앱에서 삭제됩니다.';

  @override
  String get settingsResetConfirm => '초기화';

  @override
  String get settingsResetClearing => '초기화 중…';

  @override
  String get settingsResetDone => '설정, 즐겨찾기, 시청 기록을 지웠습니다.';

  @override
  String get settingsResetRefused => '초기화하지 못했습니다. 변경된 것은 없습니다.';

  @override
  String get settingsResetNeedsRoom => '여유 공간이 필요할 수 있습니다.';

  @override
  String get settingsResetPartly => '일부 항목은 지우지 못했습니다.';

  @override
  String get settingsResetAgain =>
      'SkyStream을 다시 시작한 후 다시 시도해 주세요. 여유 공간이 필요할 수 있습니다.';

  @override
  String get settingsFactoryStays =>
      '완료된 다운로드는 이 기기에 남지만 SkyStream 목록에는 더 이상 표시되지 않습니다. 초기화가 끝나면 SkyStream이 종료됩니다. 다시 열면 처음부터 새로 시작합니다.';

  @override
  String get settingsFactorySure => '되돌릴 수 없다는 것을 이해했습니다';

  @override
  String get settingsFactoryStopped =>
      '초기화가 중지되었습니다. 완료되지 않은 다운로드는 삭제되었을 수 있으며, 나머지는 모두 그대로입니다. 공간을 확보한 후 다시 시도해 주세요.';

  @override
  String get settingsFactoryDownloads => '완료되지 않은 다운로드를 삭제하지 못했습니다.';

  @override
  String get settingsFactoryDownloadsOff =>
      'SkyStream을 다시 시작하면 다운로드를 다시 사용할 수 있습니다.';

  @override
  String get settingsFactorySignIns =>
      '로그인 정보를 삭제하지 못했습니다. 시스템의 비밀번호 보관함이 잠겨 있거나 응답하지 않습니다.';

  @override
  String get settingsFactoryRest => '나머지 삭제';

  @override
  String get settingsFactoryRefused =>
      'Android에서 SkyStream의 데이터 삭제를 허용하지 않았습니다. Android의 앱 정보 페이지에서 \"저장공간\"을 열고 데이터를 삭제하세요.';

  @override
  String get settingsFactoryOpenSettings => 'Android 앱 정보 열기';

  @override
  String get settingsFactoryDone => '완료되었습니다. SkyStream을 다시 열면 처음부터 새로 시작합니다.';

  @override
  String get settingsFactoryUnfinished =>
      'SkyStream에서 아직 모든 항목을 삭제하지 못했습니다. 다른 앱에서 파일을 열어 두었을 수 있습니다.';

  @override
  String get settingsResetOnly => '설정 초기화';

  @override
  String get settingsResetOnlyLine =>
      '설정이 기본값으로 돌아가고, 함께 저장된 로그인 정보는 앱에서 삭제됩니다. 나머지는 모두 유지됩니다.';

  @override
  String get settingsSearch => '설정 검색';

  @override
  String get settingsLogs => '로그';

  @override
  String get settingsLogsNote =>
      '앱의 최근 동작을 최신순으로 표시합니다. 보고서에는 이 내용과 함께 최근의 비정상 종료 기록과 기기 정보가 포함됩니다. 작품, 사이트, 폴더 이름이 들어 있을 수 있으며, 비밀번호와 키는 제외됩니다.';

  @override
  String get settingsLogsEmpty => '아직 기록된 로그가 없습니다.';

  @override
  String get settingsReportSaveAs => '저장…';

  @override
  String get settingsReportSave => '보고서 저장';

  @override
  String get settingsReportSaveLine => 'Download/Skystream에 텍스트 파일로 저장';

  @override
  String settingsReportSaved(String file) {
    return '$file 파일로 저장됨';
  }

  @override
  String get settingsReportFailed => '보고서를 작성하지 못했습니다.';

  @override
  String get settingsReportNotAllowed =>
      'SkyStream에 이 위치에 파일을 저장할 권한이 없습니다. 기기 설정에서 허용하세요.';

  @override
  String settingsLicenceCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '라이선스 $count개',
    );
    return '$_temp0';
  }

  @override
  String get settingsPoweredByFlutter => 'Flutter로 제작됨';

  @override
  String get settingsLicencesUnread => '라이선스를 읽지 못했습니다.';

  @override
  String get settingsStorage => '저장공간 및 초기화';

  @override
  String get settingsCacheNotCleared => '일부 캐시는 지우지 못했습니다.';

  @override
  String updateYouHave(String version) {
    return '현재 버전: $version';
  }

  @override
  String get updateWhatsNew => '새로운 기능';

  @override
  String get updateHide => '숨기기';

  @override
  String get updateHideLine => '뒤로 버튼을 누르면 숨겨집니다. 다운로드는 계속됩니다.';

  @override
  String updateReady(String version) {
    return 'SkyStream $version 버전을 설치할 준비가 되었습니다.';
  }

  @override
  String updateReadyWay(String settings, String about) {
    return '$settings › $about에서 설치하세요.';
  }

  @override
  String get updateNotAllowed =>
      '아직 SkyStream에 앱을 설치할 권한이 없습니다. 허용한 후 다시 시도해 주세요.';

  @override
  String get updateNotOpened => '설치 프로그램이 열리지 않았습니다. 다시 시도해 주세요.';

  @override
  String get updateGone => '다운로드한 파일이 없습니다. 다시 다운로드하세요.';

  @override
  String get updateStopped => '다운로드가 중단되었습니다. 다시 시도해 주세요.';

  @override
  String get updateNoNetwork => '네트워크에 연결되어 있지 않아 업데이트를 다운로드하지 못했습니다.';

  @override
  String get updateDamaged => '받은 파일이 손상되었습니다. 다시 시도해 주세요.';

  @override
  String updateNoRoom(String size) {
    return '공간이 부족합니다. 업데이트하려면 $size의 공간이 필요합니다.';
  }

  @override
  String get updateNoFile => '이 버전에는 이 기기용 파일이 없습니다.';

  @override
  String get updateOpenPage => '릴리스 페이지 열기';

  @override
  String updateUpToDate(String when) {
    return '최신 버전 · 확인: $when';
  }

  @override
  String updateIsAvailable(String version) {
    return 'SkyStream $version 버전으로 업데이트할 수 있습니다';
  }

  @override
  String updateComing(String percent) {
    return '다운로드 중 · $percent';
  }

  @override
  String get updateReadyLine => '설치 준비 완료';

  @override
  String get updateChecking => '확인 중…';

  @override
  String get updateNeverChecked => '아직 확인하지 않음';

  @override
  String get updateCheckNoNetwork => '확인하지 못함: 네트워크 없음';

  @override
  String get updateCheckNoAnswer => '확인하지 못함: GitHub에서 응답 없음';

  @override
  String get updateCheckTooMany => '확인하지 못했습니다. 요청이 너무 많습니다. 나중에 다시 시도해 주세요.';

  @override
  String get updateCheckUnread => '확인하지 못함: GitHub의 응답을 읽을 수 없음';

  @override
  String get providersAllOff => '제공자가 모두 꺼져 있습니다';

  @override
  String get providersAllOffBody => '\"확장 프로그램\"에서 제공자를 켜세요.';

  @override
  String get playerKeepRunningChannel => '다른 플레이어에서 토렌트 재생';

  @override
  String get playerKeepRunningTitle => 'SkyStream이 계속 실행 중입니다';

  @override
  String get playerKeepRunningText =>
      '다른 플레이어에 동영상을 보내는 중입니다. \"중지\"를 누르면 그 플레이어에서도 끝납니다.';

  @override
  String get playerKeepRunningStop => '중지';

  @override
  String extFaultOtherSystem(String what, String system, String page) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': '$system 애드온입니다. $page에서 추가하세요.',
      'other': '$system 저장소입니다. $page에서 추가하세요.',
    });
    return '$_temp0';
  }

  @override
  String get extHubChecking => '확인 중…';

  @override
  String extHubCheckingOf(int done, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: '저장소 $total개 중 $done번째 확인 중…',
      one: '저장소 $total개 확인 중…',
    );
    return '$_temp0';
  }

  @override
  String extHubUpdating(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '제공자 $count개 업데이트 중…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOffline => '오프라인 · 설치된 제공자는 사용 가능';

  @override
  String extHubAttention(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count개 확인 필요',
    );
    return '$_temp0';
  }

  @override
  String extHubNotCheckedOne(String name) {
    return '$name 확인 실패';
  }

  @override
  String extHubNotCheckedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '저장소 $count개 확인 실패',
    );
    return '$_temp0';
  }

  @override
  String extHubUpdated(int count) {
    return '$count개 업데이트됨';
  }

  @override
  String get extHubUpToDate => '모두 최신 버전';

  @override
  String get extHubAutomatic => '자동으로 업데이트됩니다';

  @override
  String get extNotChecked => '아직 확인하지 않음';

  @override
  String extChecked(String when) {
    return '$when 확인';
  }

  @override
  String get extAgoNow => '방금';

  @override
  String extAgoMinutes(int count) {
    return '$count분 전';
  }

  @override
  String extAgoHours(int count) {
    return '$count시간 전';
  }

  @override
  String extAgoDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count일 전',
    );
    return '$_temp0';
  }

  @override
  String get extRowInstalling => '설치 중…';

  @override
  String extRowUpdatingTo(String version) {
    return '$version 버전으로 업데이트 중…';
  }

  @override
  String get extRowUpdating => '업데이트 중…';

  @override
  String get extRowRemoving => '제거 중…';

  @override
  String get extRowLoading => '불러오는 중…';

  @override
  String get extRowInstallFailed => '설치 실패';

  @override
  String extRowUpdateFailedTo(String version) {
    return '$version 버전으로 업데이트 실패';
  }

  @override
  String get extRowUpdateFailed => '업데이트 실패';

  @override
  String get extRowRemoveFailed => '제거 실패';

  @override
  String extRowUpdatedTo(String version) {
    return '$version 버전으로 업데이트됨';
  }

  @override
  String get extRowUpdated => '업데이트됨';

  @override
  String get extRowRemoved => '제거됨';

  @override
  String extRowNewer(String version) {
    return '$version 버전 업데이트 가능';
  }

  @override
  String extCheckRunning(String host) {
    return '$host 로봇 인증 중…';
  }

  @override
  String extCheckUnreachable(String host) {
    return '$host에 연결할 수 없습니다';
  }

  @override
  String extCheckBlocked(String host) {
    return '$host에서 이 앱을 차단합니다';
  }

  @override
  String extCheckElsewhere(String host) {
    return '$host에서 다른 사이트로 이동합니다';
  }

  @override
  String extCheckNotCleared(String host) {
    return '$host에서 아직 로봇 인증을 요구합니다';
  }

  @override
  String get extCheckOutdated => '최신 버전의 Android System WebView가 필요합니다';

  @override
  String extCheckRefused(String host) {
    return '$host에서 여전히 이 앱을 거부합니다';
  }

  @override
  String extCheckKeepsAsking(String host) {
    return '$host에서 로봇 인증을 계속 요구합니다';
  }

  @override
  String get extInstallCopy => '이 저장소로 변경';

  @override
  String extInstallNamed(String name) {
    return '$name 설치';
  }

  @override
  String extInstallCopyNamed(String name) {
    return '$name: 이 저장소로 변경';
  }

  @override
  String get extNotInAnyRepository => '어느 저장소에도 없음';

  @override
  String get extBadgeDown => '작동 안 함';

  @override
  String get extBadgeSlow => '느림';

  @override
  String get extBadgeBeta => '베타';

  @override
  String get extBadgeNew => '신규';

  @override
  String extCountProviders(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '제공자 $countString개',
    );
    return '$_temp0';
  }

  @override
  String extCountInstalled(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString개 설치됨';
  }

  @override
  String extCountNew(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '신규 $countString개';
  }

  @override
  String get extRepoEmpty => '목록이 비어 있음';

  @override
  String get extRepoFailed => '불러오기 실패';

  @override
  String extRepoFrom(String name) {
    return '$name에서 추가됨';
  }

  @override
  String extCollectionFollows(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '저장소 $countString개 구독 중',
    );
    return '$_temp0';
  }

  @override
  String get extSectionListed => '저장소 검색 결과';

  @override
  String extSearchHint(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '제공자 검색($countString개)',
      zero: '제공자 검색',
    );
    return '$_temp0';
  }

  @override
  String extNoMatch(String query) {
    return '\"$query\"에 해당하는 제공자가 없습니다';
  }

  @override
  String get extNothingInstalled =>
      '아직 설치된 제공자가 없습니다. 아래에서 저장소를 열어 제공자를 설치하세요.';

  @override
  String get extFirstRunTitle => '제공자를 이용하려면 저장소를 추가하세요';

  @override
  String get extFirstRunBody =>
      '저장소에는 설치할 수 있는 제공자 목록이 있습니다. 주소를 붙여넣거나 코드를 입력하세요.';

  @override
  String get extAddRepository => '저장소 추가';

  @override
  String get refreshRepository => '새로고침';

  @override
  String extensionSystemOff(String system) {
    return '$system 기능이 꺼져 있습니다';
  }

  @override
  String extFormSubtitle(String version) {
    return '설정 · 버전 $version';
  }

  @override
  String get extFormProviders => '제공자';

  @override
  String get extFormNoneOn => '켜져 있는 제공자가 없습니다';

  @override
  String get extFormAddress => '웹사이트 주소';

  @override
  String get extFormAddressOwn => '확장 프로그램의 기본 주소';

  @override
  String get extFormAddressOther => '다른 주소…';

  @override
  String get extFormNothing => '설정할 항목이 없습니다.';

  @override
  String get extFormSwitchOn => '모든 설정을 보려면 확장 프로그램을 켜세요.';

  @override
  String get extFormNotRunning => '확장 프로그램이 지금 실행 중이 아닙니다';

  @override
  String get extFormReading => '설정 읽는 중…';

  @override
  String extFormMissing(String reason) {
    return '일부 설정이 표시되지 않을 수 있습니다: $reason';
  }

  @override
  String get extFormDiscardTitle => '변경 사항을 저장하지 않고 나가시겠습니까?';

  @override
  String get extFormDiscard => '저장 안 함';

  @override
  String get extFormKeepEditing => '계속 수정';

  @override
  String get extFormNotSaved => '저장하지 못했습니다. 변경한 내용은 그대로 남아 있습니다. 다시 시도해 주세요.';

  @override
  String get extFormNoRoom =>
      '이 기기에 남은 공간이 없어 저장하지 못했습니다. 변경한 내용은 그대로 남아 있습니다. 공간을 확보한 후 다시 저장하세요.';

  @override
  String get extFormSaved => '설정 저장됨';

  @override
  String extFormProvidersOff(int off, int all) {
    String _temp0 = intl.Intl.pluralLogic(
      off,
      locale: localeName,
      other: '제공자 $all개 중 $off개 꺼짐',
    );
    return '$_temp0';
  }

  @override
  String extSwapUnknown(String version, String repoName) {
    return '현재 확장 프로그램 대신 $repoName 저장소의 $version 버전을 설치하며, 이후 업데이트는 $repoName 저장소에서만 받습니다.';
  }

  @override
  String extSwapKeeps(String repoName) {
    return '이 확장 프로그램에 설정한 내용은 비밀번호를 포함해 현재 확장 프로그램에 남으며, 나중에 되돌리면 다시 사용할 수 있습니다. 새로 설치하는 확장 프로그램은 처음 상태로 시작합니다. $repoName 저장소를 신뢰하는 경우에만 설치하세요.';
  }

  @override
  String playerGoOnFrom(String time) {
    return '$time부터 계속';
  }

  @override
  String playerGoOnFromOtherDevice(String time) {
    return '다른 기기에서 멈춘 $time부터 계속';
  }

  @override
  String extInstallFrom(String name) {
    return '$name에서 설치';
  }

  @override
  String get extDetailUpdatesFrom => '업데이트 출처';

  @override
  String get extDetailAlsoIn => '다른 저장소';

  @override
  String extDetailVersionNewer(String version, String newer) {
    return '$version($newer 업데이트 가능)';
  }

  @override
  String get extDetailAuthors => '제작자';

  @override
  String get extDetailLanguages => '언어';

  @override
  String get extDetailTypes => '유형';

  @override
  String get extDetailSize => '크기';

  @override
  String get extDetailPackage => '패키지 ID';

  @override
  String get extDetailUnlisted => '계속 작동하지만 더 이상 업데이트되지 않습니다';

  @override
  String extDetailUndo(String name) {
    return '되돌리려면 $name에서 다시 설치하세요';
  }

  @override
  String extRemoveBody(String name) {
    return '$name에서 추가한 즐겨찾기는 유지됩니다. 이 확장 프로그램에 설정한 내용은 비밀번호를 포함해 설정을 삭제할 때까지 이 기기에 남습니다.';
  }

  @override
  String get extForget => '설정 삭제';

  @override
  String extForgetTitle(String name) {
    return '$name 설정을 삭제하시겠습니까?';
  }

  @override
  String get extForgetBody =>
      '이 확장 프로그램이 이 기기에 저장한 모든 내용이 비밀번호를 포함해 삭제됩니다. 다시 설치하면 처음 상태로 시작합니다.';

  @override
  String extForgotten(String name) {
    return '$name 설정을 삭제했습니다';
  }

  @override
  String extToastInstalled(String name) {
    return '$name 설치됨';
  }

  @override
  String extToastUpdated(String name) {
    return '$name 업데이트됨';
  }

  @override
  String extToastInstallFailed(String name) {
    return '$name 설치 실패';
  }

  @override
  String extToastUpdateFailed(String name) {
    return '$name 업데이트 실패';
  }

  @override
  String extToastRemoveFailed(String name) {
    return '$name 제거 실패';
  }

  @override
  String extRemoveRepoGoes(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '저장소와 그 저장소에서 설치한 제공자 $countString개가 제거됩니다.',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveRepoOnly => '저장소가 제거됩니다.';

  @override
  String get extRemoveRepoNothing => '이 저장소에서 설치한 항목은 없습니다.';

  @override
  String extRemoveRepoMoves(int count, String name) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '제공자 $countString개는 유지되며, 이후 $name에서 업데이트를 받습니다.',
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
      other: '제공자 $countString개는 유지되지만 더 이상 업데이트되지 않습니다.',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveRepoSettings => '제거되는 항목의 설정은 비밀번호를 포함해 이 기기에 남습니다.';

  @override
  String extRemoveRepoUnfollows(String name) {
    return '$name 구독이 취소됩니다.';
  }

  @override
  String get extRemoveRepoChanged => '그사이에 변경된 내용이 있습니다.';

  @override
  String extSwapRemoved(String version, String repoName) {
    return '$repoName 저장소의 $version 버전을 설치하며, 이후 업데이트는 $repoName 저장소에서만 받습니다.';
  }

  @override
  String extSwapLeft(String repoName) {
    return '제거한 확장 프로그램이 이 기기에 남긴 내용은 비밀번호를 포함해 따로 보관되며, 새로 설치하는 확장 프로그램은 이를 읽을 수 없습니다. $repoName 저장소를 신뢰하는 경우에만 설치하세요.';
  }

  @override
  String get debrid => 'Debrid';

  @override
  String get debridAbout => '토렌트를 Debrid 서비스를 통해 직접 링크로 재생합니다.';

  @override
  String get debridNotPremium => '프리미엄 계정이 아닙니다';

  @override
  String debridCodeRefused(String service) {
    return '$service에서 더 이상 이 키를 허용하지 않습니다';
  }

  @override
  String get debridCodeUnread => '지금은 저장된 키를 읽을 수 없습니다';

  @override
  String get debridStoreUnread => '지금은 보안 저장공간을 읽을 수 없습니다';

  @override
  String get debridService => '서비스';

  @override
  String get debridCode => 'Debrid 키';

  @override
  String get debridShowCode => '키 표시';

  @override
  String debridCodeFrom(String page) {
    return '$page에서 복사하세요.';
  }

  @override
  String debridCodeNeeded(String service) {
    return '$service 키를 입력하세요.';
  }

  @override
  String debridCodeNeededUnread(String service) {
    return '$service 키를 입력하세요. 지금은 저장된 키를 읽을 수 없습니다.';
  }

  @override
  String get debridCodeSaved => '키가 저장되어 있습니다.';

  @override
  String get debridReplace => '변경';

  @override
  String debridCodeWrong(String service) {
    return '$service에서 인식하지 못하는 키입니다. 계정 페이지에서 다시 복사하세요.';
  }

  @override
  String debridNoAnswer(String service) {
    return '$service에서 제시간에 응답하지 않았습니다.';
  }

  @override
  String get debridOffline => '오프라인 상태인 것 같습니다.';

  @override
  String debridTrouble(String service) {
    return '지금 $service에 문제가 있습니다.';
  }

  @override
  String debridTooMany(String service) {
    return '$service에 요청이 너무 많습니다. 1분 정도 기다려 주세요.';
  }

  @override
  String debridBlocked(String service) {
    return '$service에서 이 네트워크를 거부합니다. VPN이나 인터넷 업체가 원인일 수 있습니다.';
  }

  @override
  String debridLocked(String service) {
    return '$service에서 이 계정을 잠갔습니다.';
  }

  @override
  String debridSays(String service, String message) {
    return '$service의 메시지: $message';
  }

  @override
  String debridAnswerUnread(String service) {
    return '$service에서 보낸 응답을 SkyStream이 읽을 수 없습니다. 나중에 다시 시도해 주세요.';
  }

  @override
  String get debridNotSaved => '키를 저장하지 못했습니다. 디스크가 가득 찼는지 확인하세요.';

  @override
  String get debridNotDeleted => '키를 삭제하지 못했습니다. 디스크가 가득 찼는지 확인하세요.';

  @override
  String get debridCodeUnreadNote =>
      '지금은 저장된 키를 읽을 수 없습니다. 읽을 수 있을 때까지 Debrid는 꺼져 있습니다.';

  @override
  String get debridStoreUnreadNote =>
      '지금은 보안 저장공간을 읽을 수 없습니다. 읽을 수 있을 때까지 저장된 키는 작동하지 않습니다.';

  @override
  String get debridDisconnectBody => '저장된 키가 삭제됩니다. 다시 연동하려면 키를 다시 입력해야 합니다.';

  @override
  String get libraryReasonDebridSignIn => 'Debrid 서비스에 로그인하세요';

  @override
  String get libraryReasonDebridAccount => '지금은 Debrid 계정에 추가 불가';

  @override
  String get libraryReasonDebridFetch => 'Debrid 서비스에서 가져오지 못함';

  @override
  String get libraryDebridFetches => 'Debrid 서비스에서 가져오는 중';

  @override
  String get libraryNoticeOpen => '계속하려면 SkyStream을 여세요.';

  @override
  String libraryNoticeCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '다운로드 $countString개',
    );
    return '$_temp0';
  }

  @override
  String libraryNoticeFinishedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '다운로드 $count개 완료',
    );
    return '$_temp0';
  }

  @override
  String libraryNoticeStoppedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '다운로드 $count개 중단됨',
    );
    return '$_temp0';
  }

  @override
  String get libraryNoticeNoMemory => '이 기기의 여유 메모리가 늘어날 때까지 대기 중';

  @override
  String extInstallAll(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '모두 설치($countString개)';
  }

  @override
  String get extAllInstalled => '모두 설치됨';

  @override
  String get extStop => '중지';

  @override
  String extInstallingOf(int at, int total) {
    final intl.NumberFormat atNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String atString = atNumberFormat.format(at);
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return '$totalString개 중 $atString번째 설치 중…';
  }

  @override
  String extCountFailed(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString개 실패';
  }

  @override
  String get extInstallStopped => '중지됨';

  @override
  String extCountElsewhere(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString개는 다른 저장소에서 설치됨',
    );
    return '$_temp0';
  }

  @override
  String extInstalledFrom(String name) {
    return '$name에서 설치됨';
  }

  @override
  String get extStopFollowing => '구독 취소';

  @override
  String extStopFollowingAsk(String name) {
    return '$name 구독을 취소하시겠습니까?';
  }

  @override
  String get extStopFollowingBody =>
      '이 모음에서 추가된 저장소와 확장 프로그램은 유지됩니다. 목록에 새로 올라오는 저장소는 더 이상 추가되지 않습니다.';

  @override
  String get extCollectionBrought => '이 모음에서 추가된 저장소';

  @override
  String extCollectionMissing(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '목록에 있는 다른 저장소 $count개는 추가되어 있지 않습니다.',
    );
    return '$_temp0';
  }

  @override
  String get extCollectionBroughtNone => '목록에 있는 저장소가 하나도 추가되어 있지 않습니다.';

  @override
  String get extAddHelp => '주소를 붙여넣거나 코드를 입력하세요.';

  @override
  String get extAddField => '저장소 주소 또는 코드';

  @override
  String get extAddPaste => '붙여넣기';

  @override
  String get extAddNothingToPaste => '붙여넣을 텍스트가 없습니다';

  @override
  String get extAddAdd => '추가';

  @override
  String get extAddAdding => '추가 중…';

  @override
  String extAddReading(int done, int total) {
    return '저장소 $done/$total…';
  }

  @override
  String extAddOpenPage(String page) {
    return '$page 열기';
  }

  @override
  String extAddAdded(String name, String what) {
    return '$name 추가됨 · $what';
  }

  @override
  String extAddAddedNamed(String name) {
    return '$name 추가됨';
  }

  @override
  String extAddFollowed(int count, String name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$name에서 저장소 $count개 추가됨',
    );
    return '$_temp0';
  }

  @override
  String extAddFollowedSome(int count, int total, String name) {
    return '$name의 저장소 $total개 중 $count개 추가됨';
  }

  @override
  String extAddAlready(String name) {
    return '이미 추가됨 · $name';
  }

  @override
  String get extSettingsNeedsAttention => '설정, 확인 필요';

  @override
  String extNewsUpdatedOne(String name) {
    return '$name 업데이트됨';
  }

  @override
  String extNewsUpdatedTwo(String first, String second) {
    return '$first, $second 업데이트됨';
  }

  @override
  String extNewsUpdated(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '제공자 $count개 업데이트됨',
    );
    return '$_temp0';
  }

  @override
  String extNewsFreshOne(String name) {
    return '새 제공자: $name';
  }

  @override
  String extNewsFreshTwo(String first, String second) {
    return '새 제공자: $first, $second';
  }

  @override
  String extNewsFresh(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '새 제공자 $count개',
    );
    return '$_temp0';
  }

  @override
  String extNewsUpdatedExtensions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '확장 프로그램 $count개 업데이트됨',
    );
    return '$_temp0';
  }

  @override
  String extNewsFreshOneExtension(String name) {
    return '새 확장 프로그램: $name';
  }

  @override
  String extNewsFreshTwoExtensions(String first, String second) {
    return '새 확장 프로그램: $first, $second';
  }

  @override
  String extNewsFreshExtensions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '새 확장 프로그램 $count개',
    );
    return '$_temp0';
  }

  @override
  String extSwapMayKeep(String repoName) {
    return '이 확장 프로그램의 설정이 어느 저장소의 것인지 알 수 없으므로, 새로 설치하는 확장 프로그램이 비밀번호를 포함해 이 설정을 읽을 수 있습니다. $repoName 저장소를 신뢰하는 경우에만 설치하세요.';
  }

  @override
  String extSwapGets(String repoName) {
    return '이 확장 프로그램에 설정한 내용은 비밀번호를 포함해 $repoName 저장소의 확장 프로그램용이므로 새로 설치하는 확장 프로그램으로 넘어갑니다. $repoName 저장소를 신뢰하는 경우에만 설치하세요.';
  }

  @override
  String extSwapKeepsFor(String source, String repoName) {
    return '이 확장 프로그램에 설정한 내용은 비밀번호를 포함해 $source 저장소의 확장 프로그램용으로 보관됩니다. 새로 설치하는 확장 프로그램은 이를 읽을 수 없습니다. $repoName 저장소를 신뢰하는 경우에만 설치하세요.';
  }

  @override
  String extSwapGoesBack(String repoName) {
    return '이 확장 프로그램에 설정한 내용은 비밀번호를 포함해 현재 확장 프로그램에 남습니다. 새로 설치하는 확장 프로그램은 이전에 $repoName 저장소에서 설치했을 때 설정한 내용을 다시 사용합니다. $repoName 저장소를 신뢰하는 경우에만 설치하세요.';
  }

  @override
  String extKeptFrom(String source) {
    return '$source 저장소에서 설치했을 때의 설정이 보관되어 있습니다. 현재 확장 프로그램은 이를 읽을 수 없습니다.';
  }

  @override
  String get extKeptOld =>
      '이전 설정이 보관되어 있지만 어느 저장소의 설정인지 알 수 없습니다. 현재 확장 프로그램은 이를 읽을 수 없습니다.';

  @override
  String get extKeptUse => '여기에서 사용';

  @override
  String extKeptUseFrom(String source) {
    return '$source 저장소용 설정 사용';
  }

  @override
  String get extKeptUseOld => '이전 설정 사용';

  @override
  String extKeptTitle(String name) {
    return '보관된 $name 설정을 여기에서 사용하시겠습니까?';
  }

  @override
  String extKeptBody(String name, String source, String repoName) {
    return '사용하면 $source 저장소용으로 설정한 내용을 현재 $name 확장 프로그램이 비밀번호를 포함해 읽을 수 있게 되며, 현재 확장 프로그램에 설정한 내용은 삭제됩니다. $repoName 저장소를 신뢰하는 경우에만 진행하세요.';
  }

  @override
  String extKeptBodyOld(String name, String repoName) {
    return '어느 저장소의 설정인지 알 수 없습니다. 사용하면 현재 $name 확장 프로그램이 이 설정을 비밀번호를 포함해 읽을 수 있게 되며, 현재 확장 프로그램에 설정한 내용은 삭제됩니다. $repoName 저장소를 신뢰하는 경우에만 진행하세요.';
  }

  @override
  String extKeptUsed(String name) {
    return '이제 $name에서 이 설정을 사용합니다';
  }

  @override
  String get titleChannelDetails => '채널 정보';

  @override
  String playerQualityLowered(String quality, String better) {
    return '$quality 화질로 전환했습니다. $better 화질은 이 기기에 너무 무겁습니다.';
  }

  @override
  String get titleDownloadByDebrid => 'Debrid 서비스에서 이 파일을 가져옵니다';

  @override
  String get titleDownloadAllByDebrid => 'Debrid 서비스에서 이 에피소드들을 가져옵니다';

  @override
  String titleDebridRefused(String service) {
    return '$service에서 키를 거부함';
  }

  @override
  String titleDebridRefusedWay(
    String settings,
    String accounts,
    String debrid,
  ) {
    return '$settings › $accounts › $debrid에서 다시 입력하세요.';
  }

  @override
  String extRowMoved(String name) {
    return '이제 $name에서 업데이트를 받습니다';
  }

  @override
  String get extAboutProvider => '제공자 정보';

  @override
  String extHubPaused(String system) {
    return '$system 꺼짐 · 업데이트 일시 중지됨';
  }

  @override
  String get extNuvioSwitch => 'Nuvio 스크레이퍼';

  @override
  String get extNuvioOn => '다른 확장 프로그램과 함께 영화와 드라마의 소스를 찾습니다.';

  @override
  String get extNuvioOff => '꺼짐: 스크레이퍼로 소스를 찾지 않습니다. 제거되는 항목은 없습니다.';

  @override
  String get extLeftForgetOne => '설정 삭제';

  @override
  String get extLeftForget => '설정 삭제';

  @override
  String extLeftBehind(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '제공자 $countString개의 설정이 남아 있습니다',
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
      other: '제공자 $countString개의 설정 남음',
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
      other: '제공자 $countString개의 설정을 삭제하시겠습니까?',
    );
    return '$_temp0';
  }

  @override
  String get extLeftBody => '비밀번호도 삭제됩니다. 이 작업은 되돌릴 수 없습니다.';

  @override
  String extLeftForgotten(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '제공자 $countString개의 설정을 삭제했습니다',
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
      other: '제공자 $countString개의 설정을 삭제하지 못했습니다',
    );
    return '$_temp0';
  }

  @override
  String get extLeftNone => '삭제할 설정이 없습니다';

  @override
  String extHubUpdatingExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '확장 프로그램 $countString개 업데이트 중…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineExtensions => '오프라인 · 설치된 항목은 사용 가능';

  @override
  String get extHubAutomaticExtensions => '자동으로 업데이트됩니다';

  @override
  String extCountExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '확장 프로그램 $countString개',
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
      other: '확장 프로그램 검색($countString개)',
      zero: '확장 프로그램 검색',
    );
    return '$_temp0';
  }

  @override
  String extNoMatchExtensions(String query) {
    return '\"$query\"에 해당하는 확장 프로그램이 없습니다';
  }

  @override
  String get extNothingInstalledExtensions =>
      '아직 설치된 확장 프로그램이 없습니다. 아래에서 저장소를 열어 확장 프로그램을 설치하세요.';

  @override
  String get extFirstRunExtensionsTitle => '확장 프로그램을 이용하려면 저장소를 추가하세요';

  @override
  String get extFirstRunExtensionsBody =>
      '저장소에는 설치할 수 있는 확장 프로그램 목록이 있습니다. 주소를 붙여넣거나 코드를 입력하세요.';

  @override
  String extRemoveRepoGoesExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '저장소와 그 저장소에서 설치한 확장 프로그램 $countString개가 제거됩니다.',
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
      other: '확장 프로그램 $countString개는 유지되지만 더 이상 업데이트되지 않습니다.',
    );
    return '$_temp0';
  }

  @override
  String get extAboutExtension => '확장 프로그램 정보';

  @override
  String get extAboutScraper => '스크레이퍼 정보';

  @override
  String extRemoveBodyBookmarks(String name) {
    return '$name에서 추가한 즐겨찾기는 유지됩니다.';
  }

  @override
  String get extAddHelpLink => '주소나 cloudstreamrepo:// 링크를 붙여넣거나 코드를 입력하세요.';

  @override
  String get extAddsRepositories => '저장소를 추가합니다';

  @override
  String extNamesAndMore(String names, int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$names 외 $countString개';
  }

  @override
  String extRowNewerPaused(String version, String system) {
    return '$version 버전이 준비되었습니다. $system 기능을 켜면 설치됩니다.';
  }

  @override
  String extAddedBy(String name) {
    return '$name에서 추가함';
  }

  @override
  String extOpenSite(String host) {
    return '$host 열기';
  }

  @override
  String extSupportCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '지원 메시지($countString개)';
  }

  @override
  String get extWindowOpening => '설정 여는 중…';

  @override
  String get extWindowOpeningMessages => '메시지 여는 중…';

  @override
  String get extWindowNone => '더 이상 설정 창이 없습니다';

  @override
  String get extWindowNoMessages => '더 이상 메시지가 없습니다';

  @override
  String get extWindowNotOpened => '창을 열지 못했습니다';

  @override
  String get extWindowApplying => '설정 적용 중…';

  @override
  String get extWindowApplied => '설정 적용됨';

  @override
  String get extWindowNotApplied => '저장했지만 지금은 불러올 수 없습니다';

  @override
  String get extWindowStopped => '창이 비정상 종료되었습니다';

  @override
  String extWhy(String what, String why) {
    return '$what: $why';
  }

  @override
  String get libraryOnlyOneHere => '이 기기는 메모리가 적어 하나만 사용합니다';

  @override
  String get extFormPassword => '비밀번호가 저장되어 있습니다';

  @override
  String get extFormPasswordShut => '비밀번호가 저장되어 있지만 지금은 읽을 수 없습니다';

  @override
  String get extFormPasswordLost => '저장된 비밀번호를 더 이상 읽을 수 없습니다';

  @override
  String get extFormPasswordReplace => '변경';

  @override
  String get extFormPasswordRemove => '삭제';

  @override
  String get extFormPasswordGoes => '저장하면 삭제됩니다';

  @override
  String get extFormPasswordEmpty => '저장된 비밀번호를 유지하려면 비워 두세요.';

  @override
  String get extFormNoNumber => '숫자가 아닙니다';

  @override
  String get extFormNotChosen => '선택되지 않음';

  @override
  String get extFormDefaults => '기본값 사용';

  @override
  String get extFormShut =>
      '이 기기의 보안 저장공간이 응답하지 않아 지금은 저장된 비밀번호를 읽을 수 없습니다. 읽을 수 있을 때까지 이 스크레이퍼는 실행되지 않습니다.';

  @override
  String get extFormLost =>
      '저장된 설정 중 일부를 이 기기에서 더 이상 읽을 수 없습니다. 다시 입력하고 저장할 때까지 이 스크레이퍼는 실행되지 않습니다.';

  @override
  String get extFormKeyShut =>
      '이 기기의 보안 저장공간이 응답하지 않아 저장하지 못했습니다. 변경한 내용은 그대로 남아 있습니다. 다시 시도해 주세요. \"그래도 저장\"을 누르면 스크레이퍼에 저장한 다른 비밀번호를 모두 다시 입력해야 합니다.';

  @override
  String get extFormUnread => '지금은 저장된 설정을 읽을 수 없습니다. 설정은 그대로 보관됩니다.';

  @override
  String extFormNoFields(String reason) {
    return '$reason. 저장된 설정은 그대로 보관됩니다.';
  }

  @override
  String extCountScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '스크레이퍼 $countString개',
    );
    return '$_temp0';
  }

  @override
  String extCountOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString개 켜짐';
  }

  @override
  String extCountGone(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString개 제거됨';
  }

  @override
  String get extNotCheckedNow => '확인 안 됨';

  @override
  String extSearchHintScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '스크레이퍼 검색($countString개)',
      zero: '스크레이퍼 검색',
    );
    return '$_temp0';
  }

  @override
  String extNoMatchScrapers(String query) {
    return '\"$query\"에 해당하는 스크레이퍼가 없습니다';
  }

  @override
  String get extNothingOn => '켜져 있는 스크레이퍼가 없습니다. 아래에서 저장소를 열어 스크레이퍼를 켜세요.';

  @override
  String get extFirstRunScrapersTitle => '스크레이퍼를 이용하려면 저장소를 추가하세요';

  @override
  String get extFirstRunScrapersBody =>
      '저장소에는 켤 수 있는 스크레이퍼 목록이 있습니다. 저장소 주소를 붙여넣으세요.';

  @override
  String extHubUpdatingScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '스크레이퍼 $countString개 업데이트 중…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineScrapers => '오프라인 · 스크레이퍼 변경 없음';

  @override
  String get extHubAutomaticScrapers => '자동으로 업데이트됩니다';

  @override
  String get extTest => '테스트';

  @override
  String get extTesting => '테스트 중…';

  @override
  String extTestSources(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '소스 $countString개',
    );
    return '$_temp0';
  }

  @override
  String extTestHeight(String height) {
    return '최대 ${height}p';
  }

  @override
  String get extTestNone => '테스트 작품의 소스가 없습니다';

  @override
  String get extTestNoneWhy => '소규모 사이트나 지역 사이트용 스크레이퍼에는 이 작품이 없을 수 있습니다';

  @override
  String get extTestFailed => '테스트 실패';

  @override
  String extTestFailedWhy(String reason) {
    return '테스트 실패: $reason';
  }

  @override
  String get extPasswordMissing => '비밀번호가 없습니다';

  @override
  String get extPasswordMissingWhy =>
      '저장된 비밀번호를 이 기기에서 읽을 수 없습니다. 스크레이퍼 설정에서 다시 입력하세요.';

  @override
  String extLeftOut(String name) {
    return '$name 스크레이퍼와 함께 실행할 수 없습니다';
  }

  @override
  String get extLeftOutWhy => '둘 중 하나만 켤 수 있습니다. 이 스크레이퍼를 사용하려면 다른 하나를 꺼야 합니다';

  @override
  String get extBadgeOffByDefault => '기본값: 꺼짐';

  @override
  String get extBadgeLimited => '제한적';

  @override
  String get extBadgeNotHere => '이 기기 미지원';

  @override
  String get extMarkOffByDefault => '제작자가 꺼 둔 상태로 제공하므로 직접 켜야 합니다';

  @override
  String get extMarkLimited => '제작자에 따르면 찾을 수 있는 소스가 적습니다';

  @override
  String get extMarkNotHere => '다른 종류의 기기용으로 만들어져 여기에서는 켤 수 없습니다';

  @override
  String get extDetailFormats => '형식';

  @override
  String get extTurnAllOn => '모두 켜기';

  @override
  String get extTurnAllOff => '모두 끄기';

  @override
  String extTurnedOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '스크레이퍼 $countString개를 켰습니다',
      zero: '이미 모두 켜져 있습니다',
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
      other: '스크레이퍼 $countString개를 껐습니다',
      zero: '이미 모두 꺼져 있습니다',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveScrapers =>
      '이 저장소의 스크레이퍼가 설정, 비밀번호와 함께 이 기기에서 제거됩니다. 다른 저장소의 스크레이퍼도 사용하는 설정은 유지됩니다.';

  @override
  String extRemoveScrapersOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '이 저장소의 스크레이퍼 중 $countString개가 켜져 있습니다.',
      zero: '이 저장소에는 켜져 있는 스크레이퍼가 없습니다.',
    );
    return '$_temp0';
  }

  @override
  String get extAddHelpAddress => 'Nuvio 저장소의 매니페스트 주소를 붙여넣으세요.';

  @override
  String get extAddFieldAddress => '저장소 주소';

  @override
  String get libraryFolderLost =>
      'SkyStream 자체 폴더에 저장됩니다. 이전 다운로드 폴더는 앱에서 더 이상 사용할 수 없습니다.';

  @override
  String migrationPartFailed(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': '설정을 가져오지 못했습니다.',
      'secrets': '로그인 정보를 가져오지 못했습니다.',
      'history': '시청 기록을 가져오지 못했습니다.',
      'library': '즐겨찾기를 가져오지 못했습니다.',
      'downloads': '다운로드를 가져오지 못했습니다.',
      'extensionData': '확장 프로그램에 저장된 데이터를 가져오지 못했습니다.',
      'extensions': '확장 프로그램을 가져오지 못했습니다.',
      'other': '라이브러리 일부를 가져오지 못했습니다.',
    });
    return '$_temp0';
  }

  @override
  String get migrationPartHint => '다시 시도하거나 이 부분을 건너뛰세요. 데이터는 이 기기에 그대로 남습니다.';

  @override
  String migrationStoppedAt(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': '설정을 옮기다가 중지되었습니다.',
      'secrets': '로그인 정보를 옮기다가 중지되었습니다.',
      'history': '시청 기록을 옮기다가 중지되었습니다.',
      'library': '즐겨찾기를 옮기다가 중지되었습니다.',
      'downloads': '다운로드를 옮기다가 중지되었습니다.',
      'extensionData': '확장 프로그램에 저장된 데이터를 옮기다가 중지되었습니다.',
      'extensions': '확장 프로그램을 옮기다가 중지되었습니다.',
      'other': '라이브러리 일부를 옮기다가 중지되었습니다.',
    });
    return '$_temp0 다시 시도하거나 이 부분을 건너뛰세요. 데이터는 이 기기에 그대로 남습니다.';
  }

  @override
  String get migrationStoppedAgain =>
      '다시 시도하거나 나머지를 건너뛰세요. 데이터는 이 기기에 그대로 남습니다.';

  @override
  String get migrationNoRoom => '이 기기에 남은 공간이 없습니다.';

  @override
  String get migrationNoRoomHint =>
      '공간을 확보한 후 다시 시도해 주세요. 지금 SkyStream을 열 수도 있으며, 이 경우 다음에 시작할 때 다시 시도합니다.';

  @override
  String get migrationNoRoomOnly => '공간을 확보한 후 다시 시도해 주세요.';

  @override
  String get migrationNotRead => '라이브러리 업데이트를 마치지 못했습니다.';

  @override
  String get migrationNotReadHint =>
      '다시 시도해 주세요. 지금 SkyStream을 열 수도 있으며, 이 경우 다음에 시작할 때 다시 시도합니다.';

  @override
  String get migrationTryAgain => '재시도';

  @override
  String get migrationContinue => '이 부분 건너뛰기';

  @override
  String get migrationContinueRest => '나머지 건너뛰기';

  @override
  String get migrationNotNow => '나중에';

  @override
  String get importNewsTitle => '이전 버전에서 일부 항목을 가져오지 못했습니다';

  @override
  String importNewsPart(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': '설정',
      'secrets': '로그인 정보',
      'history': '시청 기록',
      'library': '즐겨찾기',
      'downloads': '다운로드',
      'extensionData': '확장 프로그램에 저장된 데이터',
      'extensions': '확장 프로그램',
      'other': '라이브러리 일부',
    });
    return '$_temp0';
  }

  @override
  String importNewsStays(String settings, String app) {
    return '이전 버전의 데이터는 아직 이 기기에 있습니다. 지금 다시 시도하거나 나중에 $settings › $app에서 시도하세요.';
  }

  @override
  String importNewsExtensions(int count, String settings) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '확장 프로그램 $count개를 다시 설치해야 합니다',
    );
    return '$settings에서 $_temp0.';
  }

  @override
  String importNewsSignIns(String settings, String accounts) {
    return '이전에 시청 기록 동기화 서비스에 로그인했다면 $settings › $accounts에서 다시 로그인하세요.';
  }

  @override
  String get homeNoPageBody =>
      '설치된 확장 프로그램에는 홈에 표시할 페이지가 없습니다. \"탐색\"이나 \"검색\"에서 작품을 찾아보세요.';

  @override
  String get extAddonsTitle => '내 애드온';

  @override
  String get extAddonsOrder =>
      '이 순서대로 검색합니다. 작품의 상세 정보는 정보가 있는 첫 번째 애드온에서 가져옵니다.';

  @override
  String get extAddonsNone => '아직 애드온이 없습니다. 주소로 추가하거나 아래에서 선택하세요.';

  @override
  String get extAddonLink => '애드온 링크';

  @override
  String get extAddonHelp =>
      '애드온 주소나 stremio:// 링크를 붙여넣으세요. 웹사이트에서 애드온을 설정했다면 그곳의 Install 버튼에 연결된 링크를 복사하세요.';

  @override
  String get extAddonCatalogs => '카탈로그';

  @override
  String extAddonAnswered(String when) {
    return '$when 응답함';
  }

  @override
  String extAddonNoAnswer(String when, String reason) {
    return '$when 응답 없음: $reason';
  }

  @override
  String get extAddonNeedsSetup => '설정되지 않음';

  @override
  String get extAddonOffHelps => '꺼짐. 다른 애드온에 상세 정보와 검색은 계속 제공합니다.';

  @override
  String get extAddonSetUp => '설정하기';

  @override
  String extAddonSetUpNamed(String name) {
    return '$name 설정하기';
  }

  @override
  String extAddonSetUpElsewhere(String host) {
    return '휴대전화나 컴퓨터로 $host에서 설정한 다음, 받은 링크를 추가하세요.';
  }

  @override
  String get extAddonConfigure => '브라우저에서 설정';

  @override
  String get extAddonAgain => '다시 추가';

  @override
  String extAddonAgainNamed(String name) {
    return '$name 다시 추가';
  }

  @override
  String extAddonPriority(int place, int count) {
    return '우선순위: $count개 중 $place번째';
  }

  @override
  String get extAddonMoveUp => '위로 이동';

  @override
  String get extAddonMoveDown => '아래로 이동';

  @override
  String get extAddonCheck => '이 애드온 확인';

  @override
  String get extAddonHelps => '다른 애드온 돕기';

  @override
  String get extAddonHelpsLine =>
      '다른 애드온에 상세 정보나 검색이 없을 때 대신 제공합니다. 끄면 일부 작품이 열리지 않습니다.';

  @override
  String get extAddonRemoveBody =>
      '이 애드온의 카탈로그와 소스가 사라집니다. 이 애드온에서 추가한 즐겨찾기는 유지되며, 다른 애드온에도 있는 작품이면 열 수 있습니다.';

  @override
  String get extAddonRemoveHelps => '제거해도 다른 애드온에 상세 정보와 검색은 계속 제공합니다.';

  @override
  String extAddonReplaced(String name) {
    return '$name 애드온을 업데이트했습니다. 이전 설정이 새 설정으로 바뀌었습니다.';
  }

  @override
  String get extAddonServer => '서버';

  @override
  String get extAddonGives => '제공 항목';

  @override
  String get extAddonAbout => '애드온 정보';

  @override
  String extAddonSearchHint(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '애드온 검색($count개)',
      zero: '애드온 검색',
    );
    return '$_temp0';
  }

  @override
  String extAddonNoMatch(String query) {
    return '\"$query\"에 해당하는 애드온이 없습니다';
  }

  @override
  String get extAboutCinemeta => 'Stremio에서 제공하는 영화 및 드라마 목록과 상세 정보';

  @override
  String get extAboutOpenSubtitles => '다양한 언어의 자막';

  @override
  String get extDiscoverTitle => '애드온 찾아보기';

  @override
  String extDiscoverFailed(String reason) {
    return '애드온 목록을 불러오지 못했습니다: $reason';
  }

  @override
  String get extDiscoverEmpty => '지금은 Stremio의 목록이 비어 있습니다.';

  @override
  String get extDiscoverOffline => '오프라인 상태입니다. 연결되면 다시 시도해 주세요.';

  @override
  String get extDiscoverUnread => 'Stremio의 목록을 읽지 못했습니다. 나중에 다시 시도해 주세요.';

  @override
  String extHubCheckingAddons(int done, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: '애드온 $total개 중 $done번째 확인 중…',
      one: '애드온 $total개 확인 중…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineAddons => '오프라인 · 애드온은 인터넷 연결 필요';

  @override
  String extHubNotCheckedAddons(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '애드온 $count개 확인 실패',
    );
    return '$_temp0';
  }

  @override
  String get extHubAutomaticAddons => '자동으로 업데이트됩니다';

  @override
  String get extUpdateWebView => 'WebView 업데이트';

  @override
  String get libraryAllDownloads => '모든 다운로드';

  @override
  String extHomeShows(String name) {
    return '이제 홈에 $name 작품이 표시됩니다';
  }

  @override
  String get extAddonOnExplore => '이 애드온의 카탈로그는 \"탐색\"에 있습니다';

  @override
  String get extensionPageAsks => '웹페이지';

  @override
  String get extListInstalled => '설치된 모든 항목';

  @override
  String get extReposInUse => '사용 중';

  @override
  String get extReposMore => '다른 저장소';

  @override
  String extSearchRepositories(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '저장소 검색($countString개)',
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

    return '$totalString개 중 $countString개 설치됨';
  }

  @override
  String extOnOfTotal(int count, int total) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return '$totalString개 중 $countString개 켜짐';
  }

  @override
  String playerSubtitleKeyRefused(
    String service,
    String settings,
    String accounts,
  ) {
    return '$service에서 API 키를 인식하지 못합니다. $settings › $accounts에서 다시 입력하세요.';
  }

  @override
  String playerSubtitleSignInRefused(
    String service,
    String settings,
    String accounts,
  ) {
    return '$service에서 사용자 이름이나 비밀번호를 인식하지 못합니다. $settings › $accounts에서 다시 입력하세요.';
  }

  @override
  String get extReposFollowed => '구독 중인 목록';

  @override
  String playerQualityLoweredSlow(String quality, String better) {
    return '$quality 화질로 전환했습니다. $better 화질로 재생하기에는 연결이 너무 느립니다.';
  }

  @override
  String playerSourceChangedSlow(String source, String before) {
    return '$source 소스로 전환했습니다. $before 소스는 불러오기가 너무 느렸습니다.';
  }

  @override
  String playerTooSlowOffer(String options, String tab) {
    return '이 소스는 불러오는 속도가 너무 느립니다. 다른 선택: $options › $tab';
  }

  @override
  String playOnDevice(String name) {
    return '$name에서 재생';
  }

  @override
  String playOnSent(String name) {
    return '$name에 보냈습니다';
  }

  @override
  String playOnNotReached(String name) {
    return '$name 기기가 응답하지 않습니다. 해당 기기에서 SkyStream을 여세요. 두 기기가 같은 Wi-Fi에 연결되어 있어야 합니다.';
  }

  @override
  String playOnRefused(String name) {
    return '$name에서 이 작품을 열 수 없었습니다.';
  }

  @override
  String get phoneRemote => '휴대전화 리모컨';

  @override
  String get phoneRemoteLineHere => '휴대전화로 이 기기의 SkyStream 제어';

  @override
  String get phoneRemoteLinePhone => 'TV나 컴퓨터의 SkyStream 제어';

  @override
  String get remoteAllow => '휴대전화로 SkyStream 제어 허용';

  @override
  String get remoteAllowLine => '인터넷 없이 홈 네트워크로 연결됩니다';

  @override
  String get remoteStepNetwork => '휴대전화를 같은 홈 네트워크에 연결하세요.';

  @override
  String remoteStepOpen(String settings, String page) {
    return '휴대전화에서 SkyStream을 열고 $settings › $page 페이지로 이동하세요.';
  }

  @override
  String remoteStepChoose(String name) {
    return '거기에서 $name 기기를 선택하고 이 코드를 입력하세요:';
  }

  @override
  String get remoteScan => '또는 휴대전화 카메라로 이 QR 코드를 스캔하세요.';

  @override
  String get remoteQrCode => '휴대전화를 연결하는 QR 코드';

  @override
  String remoteAddressHere(String address) {
    return '휴대전화에서 이 기기를 찾을 수 없나요? 휴대전화에 이 주소를 입력하세요: $address';
  }

  @override
  String get remoteCodeSpent => '잘못된 코드가 너무 많이 입력되었습니다.';

  @override
  String get remotePhones => '휴대전화';

  @override
  String get remotePhoneUnnamed => '이름 없는 휴대전화';

  @override
  String get remoteForgetPhone =>
      '다시 연결할 때까지 그 휴대전화로 이 기기의 SkyStream을 제어할 수 없습니다.';

  @override
  String get remoteForgetDevice => '다시 연결할 때까지 이 휴대전화로 해당 기기를 제어할 수 없습니다.';

  @override
  String get remoteNotSeen =>
      '휴대전화에서 이 기기를 자동으로 찾을 수 없습니다. 휴대전화에 이 기기의 주소를 입력하세요.';

  @override
  String get remoteNotAllowed =>
      'SkyStream에 네트워크의 기기를 찾을 권한이 없습니다. 이 기기의 설정에 있는 \"로컬 네트워크\"에서 허용하세요.';

  @override
  String get remoteNotOpened => '휴대전화 리모컨을 켜지 못했습니다.';

  @override
  String get remoteNoNetwork => '이 기기는 홈 네트워크에 연결되어 있지 않습니다.';

  @override
  String get remoteWindows =>
      '휴대전화가 연결되지 않나요? Windows에서 이 네트워크를 \"개인\"으로 설정하세요. 그래도 안 되면 관리자가 방화벽에서 SkyStream을 허용해야 합니다.';

  @override
  String get remoteYourDevices => '내 기기';

  @override
  String get remoteNearby => '이 네트워크의 기기';

  @override
  String get remoteLooking => 'TV와 컴퓨터를 찾는 중…';

  @override
  String remoteHowTo(String settings, String page) {
    return 'TV나 컴퓨터에서 SkyStream을 열고 $settings › $page 페이지에서 켜세요. 두 기기가 같은 Wi-Fi에 연결되어 있어야 합니다. 호텔처럼 기기 간 연결을 막는 네트워크에서는 사용할 수 없습니다.';
  }

  @override
  String get remoteTypeAddress => '주소 입력';

  @override
  String get remoteTypeAddressLine => 'TV나 컴퓨터의 코드 아래에 표시됩니다';

  @override
  String get remoteAddress => '주소';

  @override
  String get remoteAddressWrong => '홈 네트워크의 주소가 아닙니다';

  @override
  String get remoteNobodyThere => '이 주소에서 SkyStream이 응답하지 않습니다';

  @override
  String remoteCodeHelp(String name) {
    return '$name에 표시된 6자리 숫자를 입력하세요.';
  }

  @override
  String get remoteConnect => '연결';

  @override
  String remoteInvite(String name) {
    return '이 휴대전화를 $name에 연결하시겠습니까?';
  }

  @override
  String get remoteInviteBody => '연결하면 이 휴대전화로 해당 기기의 SkyStream을 제어할 수 있습니다.';

  @override
  String remoteInviteKnown(String name) {
    return '$name 기기는 이미 연결되어 있습니다. 방금 그 기기 화면의 코드를 스캔한 경우에만 다시 연결하세요.';
  }

  @override
  String get remoteWrongCode => '코드가 올바르지 않습니다. 화면을 확인하고 다시 입력하세요.';

  @override
  String remoteShowsNone(String name, String settings, String page) {
    return '지금 $name에 표시된 코드가 없습니다. 해당 기기에서 $settings › $page 페이지를 여세요.';
  }

  @override
  String remoteBusy(String name) {
    return '$name 기기가 다른 휴대전화와 연결하는 중입니다. 잠시 후 다시 시도해 주세요.';
  }

  @override
  String remoteForgotten(String name) {
    return '$name에 이 휴대전화가 더 이상 등록되어 있지 않습니다. 다시 연결하세요.';
  }

  @override
  String remoteVersions(String name) {
    return '이 휴대전화와 $name 기기의 SkyStream을 업데이트하세요.';
  }

  @override
  String remoteConnecting(String name) {
    return '$name에 연결 중…';
  }

  @override
  String remotePlayingOn(String name) {
    return '$name에서 재생 중';
  }

  @override
  String remoteTitleLooking(String title) {
    return '$title 작품을 찾는 중…';
  }

  @override
  String remoteTitleMissing(String title) {
    return '확장 프로그램에서 $title 작품을 찾을 수 없습니다.';
  }

  @override
  String get remoteButtons => '버튼';

  @override
  String get remoteKeyboard => '키보드';

  @override
  String remoteTypeOn(String name) {
    return '$name에 입력';
  }

  @override
  String get remoteTypeHidden => '이미 입력된 내용은 여기에 표시되지 않습니다.';

  @override
  String get remoteUp => '위로';

  @override
  String get remoteDown => '아래로';

  @override
  String get profiles => '프로필';

  @override
  String get profilesLine => '각자 따로 쓰는 시청 기록과 즐겨찾기';

  @override
  String get profilesNote => '프로필마다 시청 기록, 즐겨찾기, 시청 기록 동기화 서비스 계정이 따로 있습니다.';

  @override
  String get profilesSwitch => '전환하려면 \"홈\" 위쪽의 프로필 그림을 누르세요.';

  @override
  String get profileSwitch => '프로필 전환';

  @override
  String get profileWho => '누가 시청하나요?';

  @override
  String get profileAdd => '프로필 추가';

  @override
  String get profilesEdit => '프로필 편집';

  @override
  String get profileEdit => '프로필 편집';

  @override
  String get profileFirst => '프로필 1';

  @override
  String profileLocked(String name) {
    return '$name, PIN 필요';
  }

  @override
  String get profileName => '이름';

  @override
  String get profileNameNeeded => '이름을 입력하세요';

  @override
  String profileNameLong(int count) {
    return '최대 $count자';
  }

  @override
  String profilesFull(int count) {
    return '이 기기에는 프로필을 최대 $count개까지 만들 수 있습니다';
  }

  @override
  String get profilePin => 'PIN';

  @override
  String get profilePinAsked => '이 프로필을 열 때 입력해야 합니다';

  @override
  String get profilePinChange => 'PIN 변경';

  @override
  String profilePinOf(String name) {
    return '$name 프로필의 PIN';
  }

  @override
  String get profilePinChoose => 'PIN 설정';

  @override
  String get profilePinAgain => 'PIN 다시 입력';

  @override
  String get profilePinDiffers => '두 PIN이 일치하지 않습니다. 다시 설정하세요.';

  @override
  String get profilePinNote => '숫자 4자리';

  @override
  String profilePinWrong(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'PIN이 틀렸습니다. $count번 더 시도할 수 있습니다',
    );
    return '$_temp0';
  }

  @override
  String profilePinWait(String time) {
    return 'PIN을 너무 많이 틀렸습니다. $time 후 다시 시도해 주세요';
  }

  @override
  String profilePinDigits(int count, int all) {
    return '$all자리 중 $count자리 입력됨';
  }

  @override
  String get profilePinDelete => '마지막 숫자 삭제';

  @override
  String get profilePinForgot => 'PIN을 잊으셨나요?';

  @override
  String profileForgetTitle(String name) {
    return '이 기기에서 \"$name\" 프로필을 제거하시겠습니까?';
  }

  @override
  String profileEmptyTitle(String name) {
    return '이 기기의 \"$name\" 프로필을 비우시겠습니까?';
  }

  @override
  String get profileForgetBody =>
      '잊어버린 PIN은 확인하거나 건너뛸 수 없습니다. 계속하면 이 기기에 있는 이 프로필의 시청 기록, 즐겨찾기, 시청 완료 표시, 시청 기록 동기화 서비스 로그인 정보가 삭제됩니다.';

  @override
  String get profileForget => '제거';

  @override
  String get profileEmpty => '비우기';

  @override
  String get profileDelete => '프로필 삭제';

  @override
  String profileDeleteTitle(String name) {
    return '\"$name\" 프로필을 삭제하시겠습니까?';
  }

  @override
  String get profilesResetOthers => '이 기기의 다른 프로필도 안에 있는 모든 내용과 함께 삭제됩니다.';

  @override
  String get profileDeleteBody =>
      '이 프로필의 시청 기록, 즐겨찾기, 시청 완료 표시, 시청 기록 동기화 서비스 로그인 정보가 삭제됩니다. 동기화된 경우 다른 기기에서도 삭제됩니다.';

  @override
  String get profileKeptApart => '프로필별로 따로 보관';

  @override
  String get profileOwnHistory => '시청 기록, 즐겨찾기, 시청 완료 표시';

  @override
  String get profileOwnHistoryNote => '프로필마다 따로 있습니다';

  @override
  String get profileOwnTrackers => '시청 기록 동기화 서비스 계정';

  @override
  String get profileShared => '확장 프로그램, 다운로드, 앱 설정은 이 기기를 사용하는 모두가 공유합니다.';

  @override
  String get profilePinIsALock =>
      'PIN은 다른 사람이 프로필을 열지 못하게 합니다. 데이터를 암호화하지는 않습니다.';

  @override
  String get profileFaceSmile => '미소 짓는 얼굴';

  @override
  String get profileFaceLaugh => '크게 웃는 얼굴';

  @override
  String get profileFaceShades => '선글라스';

  @override
  String get profileFaceSurprise => '놀란 얼굴';

  @override
  String get profileFaceSquint => '눈을 질끈 감고 웃는 얼굴';

  @override
  String get profileFaceWink => '윙크';

  @override
  String get profileFaceSleep => '자는 얼굴';

  @override
  String get profileFaceTongue => '혀를 내민 얼굴';

  @override
  String get backupAndSync => '백업 및 동기화';

  @override
  String get backupAndSyncLine => '데이터를 파일로 저장하거나 파일에서 복원';

  @override
  String get backupAndSyncLineBoth => '모든 기기에서 데이터 동기화 또는 파일로 저장';

  @override
  String get backup => '백업';

  @override
  String get backupSave => '백업 저장';

  @override
  String get backupSaveLine => '시청 기록, 즐겨찾기, 확장 프로그램, 설정을 파일 하나에 저장';

  @override
  String get backupRestoreFrom => '파일에서 복원';

  @override
  String get backupRestoreFromLine => '복원하기 전에 내용을 확인할 수 있습니다';

  @override
  String get backupUndo => '마지막 복원 실행 취소';

  @override
  String get backupUndoLine => 'SkyStream을 종료하기 전까지 가능합니다';

  @override
  String get backupProtect => '비밀번호로 보호';

  @override
  String get backupOpenNote =>
      '파일을 가진 사람은 누구나 내용을 읽을 수 있습니다. 그래서 로그인 정보, API 키, 애드온 주소, 확장 프로그램이 저장한 데이터는 파일에 포함되지 않습니다.';

  @override
  String get backupSealedNote =>
      '로그인 정보를 포함한 모든 내용이 파일에 저장됩니다. 비밀번호가 없으면 아무도 파일을 열 수 없습니다. 비밀번호를 재설정할 방법은 없습니다.';

  @override
  String get backupPasswordAgain => '비밀번호 다시 입력';

  @override
  String backupPasswordShort(int count) {
    return '$count자 이상';
  }

  @override
  String get backupPasswordDiffers => '두 비밀번호가 일치하지 않습니다';

  @override
  String get backupNobody => '프로필을 하나 이상 선택하세요';

  @override
  String get backupSaveShort => '일부 로그인 정보나 키를 읽지 못해 파일에 포함되지 않았습니다.';

  @override
  String get backupSaved => '백업을 저장했습니다';

  @override
  String get backupSaveFailed => '백업을 저장하지 못했습니다';

  @override
  String backupNoneFound(String folder) {
    return '$folder 폴더에 SkyStream에서 볼 수 있는 백업이 없습니다';
  }

  @override
  String get backupOtherFile => '다른 파일 선택';

  @override
  String get backupNoWindow => '이 기기에는 파일을 선택하는 창이 없습니다.';

  @override
  String get backupNotOne => '이 파일은 SkyStream 백업이 아닙니다.';

  @override
  String get backupNewer => '더 최신 버전의 SkyStream에서 만든 백업입니다. 먼저 앱을 업데이트하세요.';

  @override
  String get backupDamaged => '이 백업은 손상되었거나 완전하지 않습니다.';

  @override
  String get backupTooLarge => '백업으로 쓰기에는 너무 큽니다.';

  @override
  String get backupOpenHelp => '이 백업은 보호되어 있습니다. 저장할 때 사용한 비밀번호를 입력하세요.';

  @override
  String get backupOpen => '백업 열기';

  @override
  String get backupWrongPassword => '이 백업의 비밀번호가 아닙니다';

  @override
  String get backupRestore => '복원';

  @override
  String backupFrom(String system, String date) {
    return '$system에서 만든 SkyStream 백업, $date';
  }

  @override
  String backupFromDate(String date) {
    return 'SkyStream 백업, $date';
  }

  @override
  String get backupTrust => '직접 만들었거나 신뢰하는 백업만 복원하세요.';

  @override
  String get backupHistory => '시청 기록 및 시청 완료 표시';

  @override
  String backupTitles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '작품 $count개',
    );
    return '$_temp0';
  }

  @override
  String backupEpisodes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '에피소드 $count개',
    );
    return '$_temp0';
  }

  @override
  String backupRepositories(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '저장소 $count개',
    );
    return '$_temp0';
  }

  @override
  String get backupSettingsHold => '플레이어, 자막, 네트워크 등';

  @override
  String get backupAccountsHold => '로그인 정보, 비밀번호, API 키';

  @override
  String get backupAccountsNone => '비밀번호가 있는 백업에만 포함됩니다';

  @override
  String get backupNone => '이 백업에는 없습니다';

  @override
  String get backupHere => '현재 이 기기에 있는 내용';

  @override
  String get backupKeep => '유지하고 추가';

  @override
  String get backupKeepNote =>
      '이 기기의 내용은 모두 유지됩니다. 양쪽에 모두 있는 항목은 더 최신인 쪽이 적용됩니다.';

  @override
  String get backupReplace => '백업으로 바꾸기';

  @override
  String get backupNotWhole =>
      '이 파일은 일부가 빠졌거나 읽을 수 없습니다. 그래서 기존 내용에 추가만 할 수 있으며, 기존 내용은 바뀌지 않습니다.';

  @override
  String get backupReplaceNote =>
      '선택한 항목은 백업에 있는 그대로 바뀝니다. 선택한 항목 중 백업에 없는 내용은 이 기기에서 삭제됩니다.';

  @override
  String get backupReplaceTitle => '이 기기의 내용을 백업으로 바꾸시겠습니까?';

  @override
  String get backupCanUndo => 'SkyStream을 종료하기 전까지 실행 취소할 수 있습니다.';

  @override
  String get backupRestored => '백업을 복원했습니다';

  @override
  String backupAdded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '항목 $count개 추가됨',
    );
    return '$_temp0';
  }

  @override
  String backupChanged(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count개 변경됨',
    );
    return '$_temp0';
  }

  @override
  String backupRemoved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count개 삭제됨',
    );
    return '$_temp0';
  }

  @override
  String get backupNothingNew => '모든 내용이 이미 이 기기에 있었습니다.';

  @override
  String backupUnread(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '항목 $count개를 읽지 못했습니다.',
    );
    return '$_temp0';
  }

  @override
  String backupAddonsByHand(String names) {
    return '다음 저장소와 애드온은 주소가 파일에 없으므로 직접 다시 추가하세요: $names';
  }

  @override
  String get backupStartsAnew => '로그인 정보를 적용하기 위해 SkyStream이 다시 시작됩니다.';

  @override
  String get backupRestoreFailed =>
      '일부 내용을 복원하지 못했습니다. 다시 시도하거나 \"백업 및 동기화\"에서 복원을 실행 취소하세요.';

  @override
  String get backupUndoTitle => '마지막 복원을 실행 취소하시겠습니까?';

  @override
  String get backupUndoBody =>
      '백업으로 추가되거나 변경된 내용은 복원 전 상태로 돌아갑니다. 복원 후에 직접 변경한 내용은 유지됩니다. 설치된 확장 프로그램도 유지됩니다.';

  @override
  String get backupUndoKeepsAccounts =>
      '복원 전에 일부 로그인 정보를 읽지 못했으므로 로그인 정보는 지금 상태로 유지됩니다.';

  @override
  String get backupUndone => '복원 실행 취소됨';

  @override
  String get collections => '컬렉션';

  @override
  String get collectionsAllBookmarks => '모든 즐겨찾기';

  @override
  String get collectionNew => '새 컬렉션';

  @override
  String get collectionAdd => '컬렉션에 추가';

  @override
  String collectionTitles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '작품 $count개',
      zero: '아직 작품이 없습니다',
    );
    return '$_temp0';
  }

  @override
  String get collectionName => '이름';

  @override
  String collectionNameFault(int count) {
    return '이름을 $count자 이내로 입력하세요.';
  }

  @override
  String get collectionRename => '이름 변경';

  @override
  String get collectionChangeOrder => '순서 변경';

  @override
  String get collectionOrderByRemote =>
      'OK 버튼을 눌러 작품을 선택하고 방향 버튼으로 옮긴 다음, OK 버튼을 다시 누르세요.';

  @override
  String get fieldPressOk => 'OK 버튼을 눌러 입력';

  @override
  String get collectionOrderByHand => '작품을 끌어서 원하는 순서로 놓으세요.';

  @override
  String collectionPlace(int number, int count) {
    return '$count개 중 $number번째';
  }

  @override
  String collectionDeleteAsk(String name) {
    return '\"$name\" 컬렉션을 삭제하시겠습니까?';
  }

  @override
  String get collectionDeleteKeeps => '이 컬렉션의 작품은 즐겨찾기에 그대로 남습니다.';

  @override
  String get collectionTakeOut => '이 컬렉션에서 제거';

  @override
  String collectionAdded(String name) {
    return '\"$name\" 컬렉션에 추가했습니다';
  }

  @override
  String collectionTakenOut(String name) {
    return '\"$name\" 컬렉션에서 제거했습니다';
  }

  @override
  String get collectionEmpty => '작품을 추가하려면 작품 메뉴에서 \"컬렉션에 추가\"를 선택하세요.';

  @override
  String get sync => '동기화';

  @override
  String get syncLine =>
      '시청 기록, 즐겨찾기, 시청 완료 표시, 확장 프로그램, 설정. 이 기기에서 전송되기 전에 암호화됩니다.';

  @override
  String get syncLater => '지금은 서버에 연결할 수 없습니다. 앱이 자동으로 다시 시도합니다.';

  @override
  String get syncWaiting =>
      '연결되었습니다. 다른 기기의 데이터를 이 기기로 가져오려면 그 기기에서도 SkyStream을 여세요.';

  @override
  String get syncGone =>
      '동기화가 종료되었습니다. 다른 기기에서 종료했거나 이 기기를 오랫동안 사용하지 않았기 때문입니다. 이 기기의 데이터는 그대로 유지됩니다. 계속하려면 동기화를 다시 켜거나 코드를 입력하세요.';

  @override
  String get syncTooOld =>
      '다른 기기의 SkyStream이 더 최신 버전입니다. 동기화를 계속하려면 이 기기에서도 업데이트하세요.';

  @override
  String get syncStuck =>
      '동기화를 계속할 수 없습니다. 이 기기의 비밀번호 보관함이 잠겨 있거나 기기 저장공간이 가득 찼습니다. 앱이 자동으로 다시 시도합니다.';

  @override
  String get syncHeld =>
      '이전에 SkyStream이 제대로 시작되지 않아 동기화가 일시 중지되었습니다. 앱을 종료했다가 다시 연 다음 한 번 더 시도해 주세요.';

  @override
  String get syncNotKept =>
      '이 기기에 동기화 키를 저장하지 못했습니다. 비밀번호 보관함이 잠겨 있을 수 있습니다. 잠금을 해제하거나 기기를 다시 시작한 다음 다시 시도해 주세요.';

  @override
  String get syncKeyUnprotected =>
      '이 기기의 보안 저장공간에 SkyStream의 동기화 키를 저장할 수 없어, 키는 앱의 설정 파일에 보관됩니다. 이 파일을 읽을 수 있으면 누구든지(Mac에서는 다른 프로그램도 포함) 기기들이 공유하는 내용을 보고 바꿀 수 있습니다.';

  @override
  String get syncYourDevices => '내 기기';

  @override
  String syncSynced(String when) {
    return '$when 동기화됨';
  }

  @override
  String get syncThisDevice => '이 기기';

  @override
  String get syncPhone => '휴대전화';

  @override
  String get syncTablet => '태블릿';

  @override
  String get syncTv => 'TV';

  @override
  String get syncComputer => '컴퓨터';

  @override
  String get syncAdd => '기기 추가';

  @override
  String get syncAddLine => '스캔하거나 입력할 코드 표시';

  @override
  String get syncPicture => 'QR 코드와 그 옆에 표시된 코드';

  @override
  String get syncScan => '다른 기기로 이 QR 코드를 스캔하세요';

  @override
  String syncOrType(String settings, String page, String enter) {
    return '또는 그 기기에서 $settings › $page › $enter 메뉴로 이동해 이 코드를 입력하세요:';
  }

  @override
  String get syncOnce => '앞으로 10분 동안 한 번만 사용 가능';

  @override
  String get syncRanOut => '이 코드는 만료되었습니다.';

  @override
  String syncCame(String name) {
    return '$name 기기가 연결되었습니다';
  }

  @override
  String get syncEnter => '코드 입력';

  @override
  String get syncEnterLine => '내 데이터가 있는 기기의 코드 사용';

  @override
  String syncEnterHelp(String settings, String page, String add) {
    return '내 데이터가 있는 기기에서 $settings › $page › $add 메뉴로 이동하세요. 그 기기에 표시된 코드를 여기에 입력하세요.';
  }

  @override
  String get syncConnecting => '연결 중… 몇 초 정도 걸릴 수 있습니다.';

  @override
  String get syncCodeShort => '코드는 영문자와 숫자 12자리입니다';

  @override
  String get syncCodeWrong =>
      '이 코드는 잘못되었거나 더 이상 사용할 수 없습니다. 코드는 10분 동안 한 번만 사용할 수 있습니다. 다른 기기에서 새 코드를 표시하세요.';

  @override
  String get syncTooMany =>
      '사용 중인 네트워크에서 시도한 횟수가 너무 많습니다. 1시간 기다린 다음 다시 시도해 주세요.';

  @override
  String get syncTooManyToday =>
      '오늘은 사용 중인 네트워크에서 시도한 횟수가 너무 많습니다. 내일 다시 시도해 주세요.';

  @override
  String get syncFull => '지금은 서버에 새 기기를 추가할 공간이 없습니다. 다른 날 다시 시도해 주세요.';

  @override
  String get syncUnreachable =>
      '서버에 연결할 수 없습니다. 인터넷 연결을 확인하거나 나중에 다시 시도해 주세요. 변경된 것은 없습니다.';

  @override
  String get syncAskTitle => '이 코드로 연결되는 기기와 데이터를 공유하시겠습니까?';

  @override
  String get syncAskShared =>
      '지금부터 이 기기와 코드로 연결되는 기기가 시청 기록, 즐겨찾기, 시청 완료 표시, 프로필, 확장 프로그램, 설정을 서로 공유합니다.';

  @override
  String get syncAskHistories =>
      '이 기기의 시청 기록과 코드로 연결되는 기기의 시청 기록이 하나로 합쳐지며, 다시 나눌 수 없습니다.';

  @override
  String syncAskProfile(String name) {
    return '이 기기의 \"$name\" 프로필과 코드로 연결되는 기기의 첫 번째 프로필이 하나가 됩니다. 두 프로필의 시청 기록이 합쳐지며, 다시 나눌 수 없습니다.';
  }

  @override
  String get syncAskStays => '로그인 정보, 키, 비밀번호, 다운로드는 공유되지 않고 이 기기에 남습니다.';

  @override
  String get syncAskOwn =>
      '이 코드가 지금 눈앞에 있는 내 기기에 표시된 경우에만 계속하세요. 다른 사람이 보낸 코드라면 그 사람이 내가 시청하는 내용을 보고 변경할 수 있으며, 그 사람의 확장 프로그램이 이 기기에 추가됩니다.';

  @override
  String get syncConnect => '연결';

  @override
  String get syncJoined => '연결되었습니다. 다른 기기의 데이터는 백그라운드에서 동기화됩니다.';

  @override
  String get syncAlready => '이미 동기화 중인 기기입니다';

  @override
  String syncAlreadyLine(String sync) {
    return '이 기기를 다른 기기와 연결하려면 먼저 여기에서 $sync 기능을 끄세요.';
  }

  @override
  String get syncOffTitle => '동기화를 끄시겠습니까?';

  @override
  String get syncOffLine =>
      '이 기기의 데이터는 여기에 그대로 남고, 다른 기기는 이 기기 없이 동기화를 계속합니다. 모든 기기에서 동기화를 종료할 수도 있습니다. 이 경우 서버에 보관된 데이터가 삭제됩니다.';

  @override
  String get syncOffHere => '이 기기만';

  @override
  String get syncOffAll => '모든 기기';

  @override
  String get syncAddons => '직접 추가해야 함';

  @override
  String syncAddonsBody(String page, String names) {
    return '주소에 개인 키가 포함되어 있을 수 있어 동기화되지 않습니다. $page 페이지에서 추가하세요: $names';
  }

  @override
  String get backupOthersToo => '이 기기와 동기화되는 내 다른 기기도 함께 변경됩니다.';

  @override
  String backupSyncIsEasier(String sync) {
    return '데이터를 다른 기기로 옮기려면 $sync 기능이 더 간편합니다. 파일이 필요 없습니다.';
  }

  @override
  String get settingsResetEndsSync =>
      '이 기기에서 동기화가 종료됩니다. 다른 기기의 데이터는 그대로 유지됩니다.';

  @override
  String get backupUndoConfirm => '복원 되돌리기';

  @override
  String get discordStatus => 'Discord 상태';

  @override
  String get discordStatusLine => '시청 중인 작품을 Discord 친구에게 표시합니다';

  @override
  String get forYou => '맞춤 추천';

  @override
  String get forYouLine => '시청 기록과 즐겨찾기를 바탕으로 고른 작품을 홈에 표시합니다';

  @override
  String get notInterested => '관심 없음';

  @override
  String accountPageHelpOpen(String service) {
    return '$service 페이지를 열어 SkyStream을 허용하세요.';
  }

  @override
  String get accountPageHelpTv =>
      '휴대전화로 QR 코드를 스캔하거나 아무 기기에서나 이 주소를 여세요. 그런 다음 SkyStream을 허용하세요.';

  @override
  String accountPageNoBrowser(String address) {
    return '브라우저가 열리지 않았습니다. 아무 기기에서나 $address 주소를 여세요.';
  }

  @override
  String get accountTmdbKeeps => '관심 목록과 평점은 TMDB에 그대로 남습니다.';

  @override
  String get tmdbWatchlist => 'TMDB 관심 목록';

  @override
  String get tmdbWatchlistAdd => 'TMDB 관심 목록에 추가';

  @override
  String get tmdbWatchlistRemove => 'TMDB 관심 목록에서 제거';

  @override
  String get tmdbWatchlistEmpty =>
      '작품을 추가하려면 작품 메뉴에서 \"TMDB 관심 목록에 추가\"를 선택하세요.';

  @override
  String get tmdbRate => 'TMDB에 평점 주기';

  @override
  String get tmdbRatingRemove => '평점 제거';

  @override
  String get tmdbRatingRemoved => '평점을 제거했습니다';

  @override
  String tmdbStars(int count) {
    return '별 10개 중 $count개';
  }

  @override
  String get debridServiceNames => 'Real-Debrid, AllDebrid, TorBox';

  @override
  String get importNewsDone => '이제 모두 가져왔습니다';

  @override
  String get importNewsNotThisTime => '이번에도 가져오지 못했습니다';

  @override
  String get importNewsStartsAnew => '가져온 항목을 표시하기 위해 SkyStream이 다시 시작됩니다.';

  @override
  String get titleOfflineSaved => '오프라인 · 다운로드한 항목 표시 중';

  @override
  String get server => '서버';

  @override
  String get serverLineOurs => '동기화와 워치파티에 SkyStream 서버를 사용합니다';

  @override
  String serverLineOwn(String server) {
    return '동기화와 워치파티에 $server 서버를 사용합니다';
  }

  @override
  String get serverLineNone => '동기화와 워치파티용: 나만의 서버';

  @override
  String get serverHelp =>
      'SkyStream은 모든 데이터를 암호화한 후에 이 기기 밖으로 보냅니다. SkyStream 서버를 사용하고 싶지 않다면 나만의 서버를 무료로 만들 수 있습니다.';

  @override
  String get serverGuide => '서버 만드는 방법';

  @override
  String get serverUse => '이 서버 사용';

  @override
  String get serverUseOurs => 'SkyStream 서버 사용';

  @override
  String get serverWantsHttps => '집 네트워크 밖에서는 주소가 https://로 시작해야 합니다.';

  @override
  String get serverNotReached => '서버가 응답하지 않습니다. 주소와 인터넷 연결을 확인해 주세요.';

  @override
  String get serverOther => '이 주소에 무언가 있지만 SkyStream용 서버가 아닙니다.';

  @override
  String get serverUnready =>
      '이 서버는 설정이 끝나지 않았거나 너무 오래되었습니다. 컴퓨터에서 설치를 다시 실행해 주세요.';

  @override
  String get serverMoveTitle => '이 기기의 현재 동기화에서 나갈까요?';

  @override
  String get serverMoveBody =>
      '이 기기는 다른 서버에서 새 동기화를 시작합니다. 이 기기의 데이터는 그대로 남습니다. 다른 기기는 이 기기 없이 함께 동기화를 계속합니다. 나중에 새 동기화에 추가해 주세요.';

  @override
  String syncAskServer(String server) {
    return '다른 기기의 동기화는 SkyStream 서버가 아닌 $server 서버를 사용합니다. 이제 이 기기도 워치파티를 포함해 그 서버를 사용하게 됩니다.';
  }

  @override
  String get syncAskServerOurs =>
      '다른 기기의 동기화는 SkyStream 서버를 사용합니다. 이제 이 기기도 워치파티를 포함해 다시 그 서버를 사용하게 됩니다.';

  @override
  String syncOtherServer(String server) {
    return '다른 기기가 다른 서버를 사용하고 있다면 먼저 여기의 \"$server\"에서 같은 서버를 선택해 주세요.';
  }

  @override
  String syncAddServer(String row, String server) {
    return '코드를 직접 입력하려면 먼저 그 기기의 \"$row\"에서 이 서버를 입력해 주세요: $server';
  }

  @override
  String partyAskTitle(String server) {
    return '$server 서버에 연결할까요?';
  }

  @override
  String get partyAskBody =>
      '이 워치파티는 SkyStream 서버가 아니라 누군가가 직접 운영하는 서버에 있습니다. 운영자는 내 인터넷 주소와 참여 시간을 볼 수 있지만 제목, 이름, 메시지는 볼 수 없습니다. 누가 초대했는지 아는 경우에만 계속하세요.';

  @override
  String partyOn(String server) {
    return '이 워치파티는 $server 서버에 있습니다.';
  }

  @override
  String get partyInviteLine =>
      '다른 사람에게 초대를 보내거나 이미지를 스캔하게 해 주세요. 코드만으로는 참여할 수 없습니다.';

  @override
  String get partyInviteCopy => '초대 복사';

  @override
  String partyInvitationLink(String title, String link) {
    return 'SkyStream에서 \"$title\" 같이 봐요. 이 링크를 열거나, SkyStream에서 설정을 열고 \"코드로 참여\"를 선택한 다음 거기에 붙여 넣어 주세요: $link';
  }

  @override
  String get partyPasteInvitation => '별도의 서버에 있는 워치파티라면 초대 전체를 여기에 붙여 넣으세요.';

  @override
  String get partyTryOurs => 'SkyStream 서버에서 찾기';

  @override
  String get titleDownloadOnMobileData => '모바일 데이터를 사용 중입니다.';
}
