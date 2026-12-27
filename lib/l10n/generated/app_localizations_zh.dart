// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String get appTitle => 'SkyStream';

  @override
  String get languageName => '简体中文';

  @override
  String get home => '首页';

  @override
  String get search => '搜索';

  @override
  String get explore => '探索';

  @override
  String get exploreAnime => '探索动漫';

  @override
  String get library => '媒体库';

  @override
  String get settings => '设置';

  @override
  String get extensions => '扩展';

  @override
  String get retry => '重试';

  @override
  String get factoryReset => '完全重置';

  @override
  String get startupError => '启动错误';

  @override
  String get general => '常规';

  @override
  String get recordWatchHistory => '记录观看历史';

  @override
  String get fullScreenMode => '全屏';

  @override
  String get defaultHomeScreen => '默认启动页';

  @override
  String get player => '播放器';

  @override
  String get defaultPlayer => '默认播放器';

  @override
  String get leftGesture => '左侧手势';

  @override
  String get rightGesture => '右侧手势';

  @override
  String get doubleTapToSeek => '双击快进/快退';

  @override
  String get swipeToSeek => '滑动快进/快退';

  @override
  String get seekDuration => '快进/快退秒数';

  @override
  String get defaultResizeMode => '默认填充模式';

  @override
  String get hardwareDecoding => '硬件解码';

  @override
  String get network => '网络';

  @override
  String get dnsOverHttps => '加密 DNS（DoH）';

  @override
  String get dohProvider => 'DoH 供应商';

  @override
  String get githubProxy => 'GitHub 代理';

  @override
  String get githubProxySubtitle => '通过 jsDelivr 转发扩展下载，以绕过运营商封锁。';

  @override
  String get manageExtensions => '管理扩展';

  @override
  String get resetDataKeepExtensions => '重置数据（保留扩展）';

  @override
  String get developer => '开发者';

  @override
  String get developerOptions => '开发者选项';

  @override
  String get about => '关于';

  @override
  String get version => '版本';

  @override
  String get openSourceLicences => '开源许可证';

  @override
  String get openSourceLicencesSubtitle => 'SkyStream 是基于 GNU GPL v3 的自由软件';

  @override
  String get appLegalese =>
      '版权所有 © 2025–2026 SkyStream 贡献者。\nSkyStream 是自由软件：你可以依据 GNU 通用公共许可证第 3 版的条款再分发和修改它。本软件绝对不提供任何担保。源代码位于 github.com/akashdh11/skystream。';

  @override
  String get enabled => '开启';

  @override
  String get disabled => '关闭';

  @override
  String get discord => 'Discord';

  @override
  String get discordSubtitle => '加入我们的服务器';

  @override
  String get telegram => 'Telegram';

  @override
  String get telegramSubtitle => '加入我们的频道';

  @override
  String developedBy(String name) {
    return '由 $name 开发';
  }

  @override
  String get system => '跟随系统';

  @override
  String get dark => '深色';

  @override
  String get light => '浅色';

  @override
  String get later => '以后再说';

  @override
  String get updateNow => '立即更新';

  @override
  String get save => '保存';

  @override
  String get cancel => '取消';

  @override
  String get close => '关闭';

  @override
  String get delete => '删除';

  @override
  String get viewDetails => '查看详情';

  @override
  String get clearAll => '清除全部';

  @override
  String get all => '全部';

  @override
  String get none => '无';

  @override
  String get confirmDownload => '确认下载';

  @override
  String get downloadNow => '立即下载';

  @override
  String get downloadUnavailable => '暂无可下载源';

  @override
  String get selectAnotherSource => '选择其他来源';

  @override
  String get watchHistoryCleared => '观看历史已清除';

  @override
  String get downloadingUpdate => '正在下载更新…';

  @override
  String updateAvailableTag(String tag) {
    return '可用更新: $tag';
  }

  @override
  String get selectProviderToStart => '选择一个供应商以开始';

  @override
  String get continueWatching => '继续观看';

  @override
  String get noInternetConnection => '无网络连接';

  @override
  String get goToDownloads => '转到下载';

  @override
  String get selectProvider => '选择供应商';

  @override
  String get searchHint => '搜索电影、剧集…';

  @override
  String get recentSearches => '最近搜索';

  @override
  String removeFromSearchHistory(String query) {
    return '从搜索历史中移除“$query”';
  }

  @override
  String get noResultsFound => '未找到结果。';

  @override
  String get popularMovies => '热门电影';

  @override
  String get popularTVShows => '热门剧集';

  @override
  String get newMovies => '最新电影';

  @override
  String get newTVShows => '最新剧集';

  @override
  String get featuredMovies => '精选电影';

  @override
  String get featuredTVShows => '精选剧集';

  @override
  String get downloads => '下载';

  @override
  String get bookmarks => '收藏';

  @override
  String get noDownloadsYet => '暂无下载内容';

  @override
  String get deleteAll => '删除全部';

  @override
  String get completed => '完成';

  @override
  String get statusFinished => '已完成';

  @override
  String get statusFailed => '失败';

  @override
  String get statusCanceled => '已取消';

  @override
  String get statusPaused => '已暂停';

  @override
  String get language => '语言';

  @override
  String get english => '英语';

  @override
  String get hindi => '印地语';

  @override
  String get kannada => '卡纳达语';

  @override
  String get unknown => '未知';

  @override
  String get on => '开';

  @override
  String get off => '关';

  @override
  String get resetDataSubtitle => '清除设置、收藏和历史，保留扩展';

  @override
  String get factoryResetSubtitle => '删除所有数据、设置和扩展';

  @override
  String get developerOptionsSubtitle => '调试工具与本地播放';

  @override
  String get loading => '加载中…';

  @override
  String get sec => '秒';

  @override
  String get min => '分';

  @override
  String playerRewindSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '快退$count秒',
    );
    return '$_temp0';
  }

  @override
  String playerForwardSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '快进$count秒',
    );
    return '$_temp0';
  }

  @override
  String get builtInPlayer => '内置播放器';

  @override
  String get customNotSet => '自定义（未设置）';

  @override
  String get left => '左侧';

  @override
  String get right => '右侧';

  @override
  String size(int size) {
    return '大小: $size';
  }

  @override
  String get background => '背景';

  @override
  String get customDohUrlLabel => '自定义 DoH 地址';

  @override
  String get enterCustomDohUrl => '输入你的 DoH URL';

  @override
  String get resetDataDialogTitle => '重置数据？';

  @override
  String get resetDataDialogContent => '这将清除设置、收藏和历史，不会删除已安装的扩展。';

  @override
  String get factoryResetDialogTitle => '完全重置？';

  @override
  String get factoryResetDialogContent => '这将删除所有内容：收藏、历史、设置和全部扩展。此操作无法撤销。';

  @override
  String get synopsis => '剧情简介';

  @override
  String get noDescription => '暂无描述。';

  @override
  String get videoAlreadyDownloadedPrompt => '此视频已下载。你想如何操作？';

  @override
  String get playNow => '立即播放';

  @override
  String get upNext => '即将播放';

  @override
  String get no => '否';

  @override
  String get downloadPaused => '下载已暂停';

  @override
  String get downloading => '下载中';

  @override
  String get speed => '速度';

  @override
  String get remaining => '剩余';

  @override
  String get resume => '恢复';

  @override
  String get pause => '暂停';

  @override
  String get subtitles => '字幕';

  @override
  String get options => '选项';

  @override
  String get noSubtitlesFound => '未找到字幕';

  @override
  String get playbackSpeed => '播放速度';

  @override
  String get resetDelay => '重置延迟';

  @override
  String get resetToDefault => '恢复默认';

  @override
  String get fontSize => '字体大小';

  @override
  String get textColor => '文字颜色';

  @override
  String get backgroundColor => '背景颜色';

  @override
  String get searchSubtitleNameHint => '字幕名称…';

  @override
  String removeRepoConfirm(String repoName) {
    return '移除 $repoName？';
  }

  @override
  String get addRepository => '添加存储库';

  @override
  String get installed => '已安装';

  @override
  String get repositories => '仓库';

  @override
  String get install => '安装';

  @override
  String installFromThisRepositoryTitle(String pluginName) {
    return '安装此存储库中的 $pluginName？';
  }

  @override
  String installFromThisRepositoryMessage(
    String source,
    String version,
    String repoName,
  ) {
    return '现有的扩展来自 $source。继续后，将改为安装 $repoName 提供的版本 $version，此后只从 $repoName 获取更新。';
  }

  @override
  String get error => '错误';

  @override
  String get ok => '确定';

  @override
  String get movies => '电影';

  @override
  String get series => '剧集';

  @override
  String get anime => '动漫';

  @override
  String get liveStreams => '电视直播';

  @override
  String get debug => '调试';

  @override
  String get startOver => '重新开始';

  @override
  String get goBack => '返回';

  @override
  String get restartApp => '重启应用';

  @override
  String get resolving => '解析中…';

  @override
  String get downloaded => '已下载';

  @override
  String get download => '下载';

  @override
  String get streamUrl => '串流地址';

  @override
  String get play => '播放';

  @override
  String pausedAt(String time) {
    return '暂停于 $time';
  }

  @override
  String get confirmClearHistory => '确定要清除所有观看历史吗？';

  @override
  String seasonWithNumber(Object number) {
    return '第 $number 季';
  }

  @override
  String get starting => '启动中…';

  @override
  String percentWatched(int percent) {
    return '已观看 $percent%';
  }

  @override
  String get sub => '中字';

  @override
  String get dub => '配音';

  @override
  String playEpisode(String label, Object season, Object episode) {
    return '$label S$season E$episode';
  }

  @override
  String playEpisodeOnly(String label, int episode) {
    return '$label E$episode';
  }

  @override
  String get debugTools => '调试工具';

  @override
  String get playLocalVideo => '播放本地视频';

  @override
  String get playLocalVideoSubtitle => '播放设备上的视频';

  @override
  String get streamUrlSubtitle => '播放网络地址';

  @override
  String get streamTorrent => '播放种子';

  @override
  String get streamTorrentSubtitle => '选择本地种子文件播放';

  @override
  String get enterVideoUrlHint => '输入视频地址 (http, magnet 等)';

  @override
  String get networkStream => '网络串流';

  @override
  String removedFromHistory(String title) {
    return '已从历史中移除 $title';
  }

  @override
  String get custom => '自定义';

  @override
  String get removeFromHistory => '从历史中移除';

  @override
  String get live => '直播';

  @override
  String get volume => '音量';

  @override
  String get decrease => '减小';

  @override
  String get increase => '增大';

  @override
  String get brightness => '亮度';

  @override
  String get fit => '适应';

  @override
  String get zoom => '填充';

  @override
  String get stretch => '拉伸';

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
    return '为 $playerName 选择来源';
  }

  @override
  String get goToExtensions => '前往扩展';

  @override
  String get availableSources => '可用来源';

  @override
  String get seasons => '季';

  @override
  String get episodes => '集';

  @override
  String get selectSourceToPlay => '在“可用来源”中选择来源即可播放。';

  @override
  String episodeCountOnly(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString 集';
  }

  @override
  String get noEpisodesFound => '未找到剧集';

  @override
  String get local => '本地';

  @override
  String get remote => '远程';

  @override
  String get torrent => '种子';

  @override
  String get unlock => '解锁';

  @override
  String get lock => '锁定';

  @override
  String get sources => '来源';

  @override
  String get tracks => '轨道';

  @override
  String get content => '内容';

  @override
  String get stats => '统计';

  @override
  String get resize => '缩放';

  @override
  String get next => '下一个';

  @override
  String get previous => '上一个';

  @override
  String get pip => '画中画';

  @override
  String get rotate => '旋转';

  @override
  String get windowed => '窗口化';

  @override
  String get fullscreen => '全屏';

  @override
  String get movieDetails => '电影详情';

  @override
  String get showDetails => '剧集详情';

  @override
  String get tagline => '宣传语';

  @override
  String get status => '状态';

  @override
  String get releaseDate => '上映日期';

  @override
  String get firstAirDate => '首播日期';

  @override
  String get originalLanguage => '原始语言';

  @override
  String get originCountry => '出品国家';

  @override
  String get budgetLabel => '预算';

  @override
  String get revenueLabel => '票房';

  @override
  String get paused => '暂停中';

  @override
  String get watched => '已观看';

  @override
  String get watching => '正在观看';

  @override
  String get lastWatched => '最后观看';

  @override
  String get movie => '电影';

  @override
  String get director => '导演';

  @override
  String get creator => '主创';

  @override
  String get showMore => '展开';

  @override
  String get showLess => '收起';

  @override
  String get viewAll => '查看全部';

  @override
  String get serverError => '服务器错误。请稍后重试。';

  @override
  String get generalError => '出了些问题。请重试。';

  @override
  String get skip => '跳过';

  @override
  String get skipIntro => '跳过片头';

  @override
  String get skipOutro => '跳过片尾';

  @override
  String get skipRecap => '跳过前情回顾';

  @override
  String get goLive => '进入直播';

  @override
  String get dismiss => '关闭';

  @override
  String get trying => '重试中';

  @override
  String get failed => '失败';

  @override
  String get selected => '已选择';

  @override
  String get playing => '播放中';

  @override
  String get pending => '等待中';

  @override
  String get openSubtitles => 'OpenSubtitles';

  @override
  String get subDl => 'SubDL';

  @override
  String get subSource => 'SubSource';

  @override
  String get unmeteredQualityPreference => 'Wi-Fi 和有线网络视频质量偏好';

  @override
  String get mobileQualityPreference => '移动网络视频质量偏好';

  @override
  String get anyNoPreference => '不限（无偏好）';

  @override
  String get accounts => '账户';

  @override
  String get connectionFailed => '连接失败';

  @override
  String get username => '用户名';

  @override
  String get password => '密码';

  @override
  String get apiKey => 'API 密钥';

  @override
  String get email => '电子邮箱';

  @override
  String get openSubtitlesAuthSubtitle => '输入您的账户凭据以获得更高限制和无广告字幕。';

  @override
  String get subDlAuthSubtitle => '直接输入您的 SubDL API 密钥，或者在下方使用您的账户凭据获取。';

  @override
  String get subSourceAuthSubtitle => 'SubSource 开箱即用，但您可以添加个人官方 API 密钥以提高可靠性。';

  @override
  String get qualityNotGuaranteed =>
      '画质无法保证。来源按此偏好排序；提供多种画质的来源会以此画质播放，没有时则用低于它的最接近画质。实际效果取决于供应商提供的内容。';

  @override
  String get keepSourcesOriginalOrder => '保持来源原始顺序';

  @override
  String get openLink => '打开链接';

  @override
  String get diagnostics => '诊断';

  @override
  String get viewLogs => '查看日志';

  @override
  String get viewLogsSubtitle => '查看应用程序活动和错误';

  @override
  String get clearCache => '清除图片和视频的临时缓存';

  @override
  String get clearCacheSubtitle => '释放图片和视频临时缓存占用的存储空间';

  @override
  String get clearCacheDialogTitle => '清除临时缓存？';

  @override
  String get clearCacheDialogContent => '这将删除临时缓存的图片和视频文件。下载内容、设置、历史和扩展都会保留。';

  @override
  String get clearCacheNow => '清除缓存';

  @override
  String get cacheCleared => '临时缓存已清除';

  @override
  String get calculating => '计算中…';

  @override
  String get playerControls => '播放器按钮';

  @override
  String get playerControlsSubtitle => '显示或隐藏播放器上的控制按钮';

  @override
  String get showPip => '画中画按钮';

  @override
  String get showResize => '缩放按钮';

  @override
  String get showRotate => '旋转按钮';

  @override
  String get showPlaybackSpeed => '播放速度按钮';

  @override
  String get showVolume => '音量按钮';

  @override
  String get showEpisodeNavigation => '上一集/下一集按钮';

  @override
  String get playerNothingToPlay => '没有可播放的内容。';

  @override
  String playerCouldNotLoadSources(String error) {
    return '无法加载来源：$error';
  }

  @override
  String get playerResolutionCancelled => '已取消。';

  @override
  String get playerNoStreamsFound => '未找到来源。';

  @override
  String get playerDrmWidevine => '此来源使用 Widevine DRM 加密，此播放器缺少所需的许可模块。';

  @override
  String get playerDrmPlayReady => '此来源使用 PlayReady DRM 加密，此播放器缺少所需的许可模块。';

  @override
  String get playerDrmLicenceServer => '此来源需要许可证服务器提供的解密密钥，但服务器未提供可用的密钥。';

  @override
  String get playerDrmUnknown => '此来源已加密，且没有可用的解密密钥。';

  @override
  String playerPlaybackFailed(String error) {
    return '播放失败：$error';
  }

  @override
  String playerNoSourcesPlayable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个来源都无法播放。',
      one: '唯一的来源无法播放。',
    );
    return '$_temp0';
  }

  @override
  String playerNoSourcesPlayableWithReason(int count, String reason) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个来源都无法播放：$reason',
      one: '唯一的来源无法播放：$reason',
    );
    return '$_temp0';
  }

  @override
  String get playerPreparingTorrent => '正在准备种子…';

  @override
  String playerTorrentPeers(
    int connected,
    int total,
    String speed,
    String loaded,
  ) {
    return '$connected/$total 个节点 · $speed · 已加载 $loaded';
  }

  @override
  String get playerReasonTorrentNotPrepared => '无法准备种子';

  @override
  String get playerReasonNoPlayableAddress => '来源没有可播放的地址';

  @override
  String get playerReasonLiveFeedDropped => '直播信号多次中断';

  @override
  String get playerReasonStreamEndedEarly => '视频提前结束';

  @override
  String get playerReasonPlaybackError => '播放出错';

  @override
  String get playerReasonSourceStoppedResponding => '来源停止响应';

  @override
  String get playerReasonSourceNeverStarted => '来源一直未能开始播放';

  @override
  String get playerReasonNetworkDropped => '网络已断开';

  @override
  String get playerSourceReachable => '可连接';

  @override
  String get playerReasonStreamEndedBeforePlaying => '视频尚未播放就已结束';

  @override
  String playerFinished(String title) {
    return '你已看完“$title”';
  }

  @override
  String get playerReconnecting => '正在重新连接…';

  @override
  String get playerWaitingForNetwork => '正在等待网络…';

  @override
  String get torrentStats => '种子统计';

  @override
  String get original => '原始大小';

  @override
  String playerTrackNumber(int id) {
    return '轨道 $id';
  }

  @override
  String get subtitleDelay => '字幕延迟';

  @override
  String get playerSourceRestoredPrevious => '该来源无法播放，已恢复之前的来源。';

  @override
  String get playerTorrentFileNotReady => '该文件尚未准备好播放。';

  @override
  String get torrentFiles => '种子中的文件';

  @override
  String get audio => '音频';

  @override
  String get noAudioTracksReported => '未检测到音轨';

  @override
  String get loadSubtitleFile => '加载字幕文件';

  @override
  String get searchSubtitlesOnline => '在线搜索';

  @override
  String get subtitleLanguage => '字幕语言';

  @override
  String subtitleSearchFailed(String error) {
    return '搜索失败：$error';
  }

  @override
  String get subtitleSearchPrompt => '搜索片名以查找字幕。';

  @override
  String get noSubtitlesFoundTryAnother => '未找到字幕。请尝试其他片名或语言，或检查网络连接。';

  @override
  String get seedsPeers => '做种 / 节点';

  @override
  String get subtitleAppearanceNote => '更改即时生效。播放视频时，也可在播放器“字幕”标签页的“字幕样式”中更改。';

  @override
  String get textSize => '文字大小';

  @override
  String get subtitleTextColour => '文字颜色';

  @override
  String get resetSubtitleAppearance => '重置字幕外观';

  @override
  String get resetSubtitleAppearanceSubtitle => '恢复为白色、22 号文字';

  @override
  String get subtitlePreviewSample => '天地玄黄，宇宙洪荒';

  @override
  String get colorWhite => '白色';

  @override
  String get colorYellow => '黄色';

  @override
  String get colorCyan => '青色';

  @override
  String get colorGreen => '绿色';

  @override
  String get colorMagenta => '品红色';

  @override
  String get colorRed => '红色';

  @override
  String get colorBlack => '黑色';

  @override
  String get colorDarkGrey => '深灰色';

  @override
  String get subtitleStyle => '字幕样式';

  @override
  String get subtitleBackgroundOpacity => '背景不透明度';

  @override
  String get subtitleOutline => '描边';

  @override
  String get subtitleOutlineNone => '无';

  @override
  String get subtitleOutlineThin => '细';

  @override
  String get subtitleOutlineNormal => '标准';

  @override
  String get subtitleOutlineThick => '粗';

  @override
  String get subtitlePosition => '位置';

  @override
  String get subtitlePositionBottom => '底部';

  @override
  String subtitlePositionRaised(int percent) {
    return '+$percent%';
  }

  @override
  String get subtitleBold => '粗体';

  @override
  String get subtitleFont => '字体';

  @override
  String get subtitleFontDefault => '默认';

  @override
  String get subtitleFontSerif => '衬线';

  @override
  String get subtitleFontMonospace => '等宽';

  @override
  String get subtitleTextOpacity => '文字不透明度';

  @override
  String subtitlePercent(int percent) {
    return '$percent%';
  }

  @override
  String get subtitleEncoding => '编码';

  @override
  String get subtitleEncodingAuto => '自动';

  @override
  String get subtitleEncodingCentralEuropean => '中欧';

  @override
  String get subtitleEncodingCyrillic => '西里尔文';

  @override
  String get subtitleEncodingWestern => '西欧';

  @override
  String get subtitleEncodingGreek => '希腊文';

  @override
  String get subtitleEncodingTurkish => '土耳其文';

  @override
  String get subtitleEncodingHebrew => '希伯来文';

  @override
  String get subtitleEncodingArabic => '阿拉伯文';

  @override
  String get subtitleEncodingBaltic => '波罗的海文';

  @override
  String get subtitleEncodingVietnamese => '越南文';

  @override
  String get stepperDecrease => '减小';

  @override
  String get stepperIncrease => '增大';

  @override
  String get playerNowPlaying => '正在播放';

  @override
  String get playerQualityFilterDropped => '没有符合画质偏好的来源，因此列出全部来源。';

  @override
  String playerSeeders(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个做种者',
    );
    return '$_temp0';
  }

  @override
  String get playerFiles => '文件';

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
    return '$count 分钟';
  }

  @override
  String get audioDelay => '音频延迟';

  @override
  String get subtitleSearchTitleFallback => '没有与此作品 ID 匹配的结果，改为显示片名匹配的结果。';

  @override
  String get subtitleSearchSeasonFallback => '没有本集的字幕。以下是整季的字幕，请核对文件名中的集数。';

  @override
  String get sourcesSearching => '正在搜索刮削器…';

  @override
  String get sourcesEmptyFiltered => '没有来源符合当前筛选条件。';

  @override
  String get sourcesEmptyAllFailed => '所有刮削器都失败了。请检查网络连接或更新刮削器。';

  @override
  String sourcesEmptySomeFailed(int failed, int total) {
    return '未找到来源。$total 个刮削器中有 $failed 个失败。';
  }

  @override
  String get sourcesEmptyNothingFound => '你的刮削器都没有此片。';

  @override
  String get subtitleDefault => '默认字幕';

  @override
  String get subtitleDefaultAuto => '自动';

  @override
  String get subtitleDefaultAutoDetail => '视频开始时使用来源所选的字幕；如果来源提供你的字幕语言，则优先使用。';

  @override
  String get subtitleDefaultOffDetail => '视频开始时不显示字幕，你仍可在播放器的“字幕”菜单中开启。';

  @override
  String get audioLanguage => '音频语言';

  @override
  String get audioLanguageAuto => '自动';

  @override
  String get audioLanguageAutoDetail => '视频开始时使用来源所选的音轨。';

  @override
  String get networkBuffer => '网络缓冲';

  @override
  String playerGettingLinks(String plugin) {
    return '正在从 $plugin 获取来源…';
  }

  @override
  String get playerSourceChecking => '检测中…';

  @override
  String get playerSourceOpening => '正在打开…';

  @override
  String get playerSourceNotChecked => '未检测';

  @override
  String get playerReasonNoAnswer => '链接无响应';

  @override
  String get playerSourceUnplayable => '无法播放';

  @override
  String get playerSourceCannotSeek => '不可快进';

  @override
  String get playerSourceNotVideo => '不是视频';

  @override
  String get nuvioPlugins => 'Nuvio 插件';

  @override
  String get stremioAddons => 'Stremio 附加组件';

  @override
  String get addonSourcesSearchTooltip => '在来源中搜索';

  @override
  String get addonSourcesCloseSearchTooltip => '关闭搜索';

  @override
  String get addonSourcesSearchHint => '附加组件、供应商、画质…';

  @override
  String get cloudStream => 'CloudStream';

  @override
  String get searchTagSkyStream => 'SkyStream';

  @override
  String get searchTagStremio => 'Stremio';

  @override
  String get searchTagNuvio => 'Nuvio';

  @override
  String get cloudStreamExtensions => 'CloudStream 扩展';

  @override
  String get cloudStreamExtensionsSubtitle => '安装和管理 CloudStream（.cs3）扩展';

  @override
  String get cloudStreamOn => '已安装扩展的供应商会出现在首页、搜索和供应商列表中。';

  @override
  String get cloudStreamOff => '已停用：不加载任何 CloudStream 扩展，也不显示其供应商。不会卸载任何内容。';

  @override
  String cloudStreamUpdatesAvailable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '有 $count 个更新',
    );
    return '$_temp0';
  }

  @override
  String get cloudStreamRemove => '移除';

  @override
  String cloudStreamProviders(String names) {
    return '供应商：$names';
  }

  @override
  String get cloudStreamUpdate => '更新';

  @override
  String cloudStreamUninstalled(String name) {
    return '已移除 $name';
  }

  @override
  String get clearanceVerify => '验证';

  @override
  String checksCheckingAll(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '正在自动处理 $count 个网站的人机验证…',
    );
    return '$_temp0';
  }

  @override
  String checksNeedYou(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个网站需要你完成人机验证',
    );
    return '$_temp0';
  }

  @override
  String checksCleared(int count) {
    return '$count 个已通过';
  }

  @override
  String checksChecking(int count) {
    return '$count 个验证中';
  }

  @override
  String checksFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个无法验证',
    );
    return '$_temp0';
  }

  @override
  String checksOpening(String site) {
    return '正在打开 $site 的验证…';
  }

  @override
  String get checksVerifyAll => '全部验证';

  @override
  String get checksShow => '显示网站';

  @override
  String get checksHide => '隐藏网站';

  @override
  String get checkStateNeedsYou => '需要你完成验证';

  @override
  String get checkStateCleared => '已通过';

  @override
  String get checkStateSearchingAgain => '已通过 · 正在重新搜索…';

  @override
  String get checkStateUnreachable => '无法连接网站';

  @override
  String get checkStateBlocked => '已被网站拦截；请关闭 VPN 后重试';

  @override
  String checkStateSentElsewhere(String host) {
    return '将浏览器转到了 $host；扩展可能需要更新';
  }

  @override
  String get checkStateStillNotCleared => '仍未通过';

  @override
  String get checkStateOutdated => '请更新 Android System WebView 以通过此网站的验证';

  @override
  String get checkStateTooOld => '此设备的浏览器版本过旧，无法通过此网站的验证';

  @override
  String get checkStateIneffective => '验证已通过，但此网站仍拒绝 SkyStream。请几分钟后重试。';

  @override
  String get checkStateKeepsAsking => '此网站反复要求验证。请稍后重试，或关闭 VPN。';

  @override
  String get checkUpdateWebView => '更新';

  @override
  String get checkAskAgain => '再次询问';

  @override
  String get checkQuietNote => '不会自动打开';

  @override
  String checkMovedFrom(String site) {
    return '从 $site 迁移而来';
  }

  @override
  String get checkCloudStreamExtension => '某个 CloudStream 扩展';

  @override
  String checkLineChecking(String site, int seconds) {
    return '正在自动处理 $site 的人机验证… $seconds 秒';
  }

  @override
  String checkLineNeedsYou(String site) {
    return '$site 需要人机验证';
  }

  @override
  String get extensionSheetCantShow => 'SkyStream 暂时无法显示此部分。';

  @override
  String get extensionSheetClose => '关闭';

  @override
  String get extensionSheetForceClose => '强制关闭';

  @override
  String get extensionSheetMore => '更多';

  @override
  String extensionSheetError(String error) {
    return '扩展未能处理此操作：$error';
  }

  @override
  String get extensionSheetFieldHint => '在此输入';

  @override
  String get extensionCopied => '已复制';

  @override
  String get extensionOpenLink => '打开链接';

  @override
  String get swipeAgainToBoost => '再次上滑可超过 100%';

  @override
  String get showStatusOngoing => '连载中';

  @override
  String get showStatusCompleted => '已完结';

  @override
  String get comingSoon => '即将推出';

  @override
  String episodeAirsOn(String date) {
    return '$date 播出';
  }

  @override
  String seasonNumberAndName(Object number, String name) {
    return '第 $number 季：$name';
  }

  @override
  String castLine(String names) {
    return '演员：$names';
  }

  @override
  String get actorRoleMain => '主要';

  @override
  String get actorRoleSupporting => '配角';

  @override
  String get actorRoleBackground => '路人';

  @override
  String get playerQuality => '画质';

  @override
  String get playerQualityAuto => '自动';

  @override
  String playerQualityAutoPlaying(String height) {
    return '自动 · $height';
  }

  @override
  String get networkBufferAuto => '自动（推荐）';

  @override
  String get networkBufferAutoHint => '根据每个视频的码率和本设备的内存确定大小。';

  @override
  String get devQoeLog => 'QoE 日志';

  @override
  String get devQoeLogSubtitle => '将播放时间写入应用日志';

  @override
  String get playerGoLive => '前往直播';

  @override
  String playerBehindLive(String time) {
    return '落后直播 $time';
  }

  @override
  String devDisplayReadout(int width, int height, String ratio) {
    return '显示：$width × $height dp，$ratio×';
  }

  @override
  String get windowMinimize => '最小化';

  @override
  String get windowMaximize => '最大化';

  @override
  String get windowRestore => '还原';

  @override
  String get windowStayOnTop => '窗口置顶';

  @override
  String get menuWindow => '窗口';

  @override
  String get menuStayOnTop => '窗口置顶';

  @override
  String get menuDisableStayOnTop => '取消窗口置顶';

  @override
  String get migrationTitle => '正在更新媒体库';

  @override
  String get migrationBody => '仅在应用更新后进行一次。历史、收藏、下载和设置都会保留。';

  @override
  String migrationProgress(int step, int steps) {
    return '第 $step 步，共 $steps 步';
  }

  @override
  String get migrationStalled => '前两次更新媒体库都没有完成。';

  @override
  String get storageNewerTitle => '此媒体库来自较新版本的 SkyStream';

  @override
  String get storageNewerBody => '请安装最新版 SkyStream 来打开媒体库。此设备上的内容没有任何改动。';

  @override
  String get safeStartNotice => 'SkyStream 连续两次启动失败，本次启动未加载扩展。';

  @override
  String get extensionsOffThisLaunch => '应用之前未能正常启动，因此本次启动不加载扩展。下次启动时会重新加载。';

  @override
  String get checkForUpdates => '检查更新';

  @override
  String get addAddon => '添加附加组件';

  @override
  String get switchOn => '启用';

  @override
  String get switchOff => '停用';

  @override
  String get catalogLastCheckFailed => '上次检查失败';

  @override
  String get catalogErrorNotARepository => '该地址不是存储库';

  @override
  String get catalogErrorUnreachable => '无法连接';

  @override
  String get catalogErrorNeedsPerson => '网站需要人机验证：请打开网站并完成验证';

  @override
  String get catalogErrorTooLarge => '文件太大，无法加载';

  @override
  String get catalogErrorBadArchive => '下载的文件不是可用的插件';

  @override
  String get catalogErrorIncompatible => '与此版本的应用不兼容';

  @override
  String get catalogErrorAlreadyAdded => '已经添加过了';

  @override
  String get catalogErrorSystemOff => '请先启用 CloudStream';

  @override
  String get catalogErrorNotListed => '存储库已不再提供';

  @override
  String get catalogErrorNameClash => '其中两个刮削器的文件名相同';

  @override
  String get catalogErrorUnexpected => '出了些问题';

  @override
  String get repositoryGeneric => '存储库';

  @override
  String get addonGeneric => '附加组件';

  @override
  String extensionsNewRepositoriesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个新存储库',
    );
    return '$_temp0';
  }

  @override
  String get searchNoExtensions => '添加扩展后即可搜索';

  @override
  String get searchSectionLoadFailed => '无法加载';

  @override
  String get extensionFailedTimeout => '响应时间过长';

  @override
  String get extensionFailedCheck => '网站需要人机验证';

  @override
  String get extensionFailedOffline => '无法连接';

  @override
  String get extensionCutShort => '未返回结果就已停止';

  @override
  String get titleMissing => '此作品的扩展未安装或已停用';

  @override
  String get titleExtensionFailed => '此作品的扩展无法加载';

  @override
  String get titleWaiting => '正在等待此作品的扩展加载';

  @override
  String get titleNotDescribed => '没有附加组件能提供此作品的信息';

  @override
  String get noStreamsFound => '未找到来源';

  @override
  String get checkingDebrid => '正在检查 Debrid…';

  @override
  String get titleNeedsTmdbKey => '此作品需要 TMDB 密钥';

  @override
  String get titleTmdbKeyRefused => 'TMDB 拒绝了密钥';

  @override
  String get titleNoDetails => '没有此作品的详细信息';

  @override
  String get titleNotLinked => '此动漫未关联 TMDB，因此无法查找来源';

  @override
  String get gridEmpty => '这里没有可显示的内容';

  @override
  String get gridLoadFailed => '无法加载此列表';

  @override
  String get gridMoreFailed => '无法加载更多';

  @override
  String get gridUnavailable => '此列表不可用';

  @override
  String get chooseProvider => '选择供应商';

  @override
  String get homeFirstRunTitle => '添加供应商，开始观看';

  @override
  String get homeFirstRunBody => 'SkyStream 本身不包含任何内容。内容由供应商提供，供应商来自你添加的存储库。';

  @override
  String get homeStepAddRepository => '添加存储库';

  @override
  String get homeStepInstallProvider => '安装供应商';

  @override
  String get homeSelectBody => '选择在首页显示的供应商，或从“扩展”中安装。';

  @override
  String get homeNothingTitle => '首页没有内容';

  @override
  String get homeNothingBody => '首页没有显示任何供应商。请选择一个，或去“探索”看看。';

  @override
  String get exploreTitles => '去探索';

  @override
  String homeUnavailableTitle(String provider) {
    return '$provider 不可用';
  }

  @override
  String get homeUnavailableBody => '该供应商可能已移除、已停用，或加载失败。首页会保留此选择。';

  @override
  String homeLoadFailedTitle(String provider) {
    return '无法加载 $provider';
  }

  @override
  String get youreOffline => '当前处于离线状态';

  @override
  String get wifiSignInTitle => '此 Wi-Fi 需要先登录';

  @override
  String get wifiSignInBody => '登录之前无法加载任何内容。';

  @override
  String get wifiSignInOpen => '登录 Wi-Fi';

  @override
  String get wifiSignInNotOpened => '无法打开登录页面。请打开设备的 Wi-Fi 设置。';

  @override
  String homeProviderEmpty(String provider) {
    return '$provider 没有可显示的内容';
  }

  @override
  String get homeOfflineSaved => '离线 · 显示上次加载的内容';

  @override
  String get homeUpdateFailedSaved => '无法更新 · 显示上次加载的内容';

  @override
  String get homeOneProviderAtATime => '首页每次只显示一个供应商';

  @override
  String get homeShowNothing => '首页不显示任何内容';

  @override
  String get searchProviders => '搜索供应商';

  @override
  String get addToBookmarks => '加入收藏';

  @override
  String get removeFromBookmarks => '取消收藏';

  @override
  String get bookmarkAddFailed => '无法加入收藏';

  @override
  String get moreOptions => '更多选项';

  @override
  String get keyHintEnter => 'Enter';

  @override
  String get keyHintDelete => 'Del';

  @override
  String homeSlidePosition(int number, int count) {
    return '第 $number 个，共 $count 个';
  }

  @override
  String get homePauseSlideshow => '暂停轮播';

  @override
  String get homePlaySlideshow => '继续轮播';

  @override
  String get homeMoreInfo => '更多信息';

  @override
  String get viewDetailsAction => '查看详情';

  @override
  String get clearWatchHistoryTitle => '清除观看历史？';

  @override
  String get clearWatchHistoryBody => '这将从“历史”和“继续观看”中移除你看过的所有内容。收藏和下载会保留。';

  @override
  String homeMinutesLeft(int minutes) {
    return '剩余 $minutes 分钟';
  }

  @override
  String get homeLiveChannel => '直播频道';

  @override
  String get removeFromHistoryAction => '从历史中移除';

  @override
  String get removeFromTraktAction => '从 Trakt 中移除';

  @override
  String get syncedFromTrakt => '已从 Trakt 同步';

  @override
  String removeFromTraktTitle(String title) {
    return '从 Trakt 中移除“$title”？';
  }

  @override
  String get removeFromTraktBody =>
      '这将从你的 Trakt 账户中移除其观看进度，与该账户同步的所有设备都会受影响。此设备上的历史会保留。';

  @override
  String get syncedRemoveFailed => '无法从 Trakt 中移除';

  @override
  String searchResultsFor(String query) {
    return '“$query”的搜索结果';
  }

  @override
  String get searchScopeAll => '所有供应商';

  @override
  String searchOnlyProvider(String provider) {
    return '仅 $provider';
  }

  @override
  String get searchClearQuery => '清除搜索';

  @override
  String get searchChipPending => '…';

  @override
  String get searchChipNone => '· 无';

  @override
  String get searchChipFailed => '失败';

  @override
  String get searchChipFailedRetry => '失败 · 重试';

  @override
  String searchChipCutShortRetry(int count) {
    return '$count 个 · 重试';
  }

  @override
  String searchChipLabelResults(String provider, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个结果',
    );
    return '$provider，$_temp0';
  }

  @override
  String searchChipLabelSearching(String provider) {
    return '$provider，正在搜索';
  }

  @override
  String searchChipLabelNone(String provider) {
    return '$provider，未找到结果';
  }

  @override
  String searchChipLabelFailed(String provider) {
    return '$provider，无法搜索';
  }

  @override
  String searchChipLabelFailedRetry(String provider) {
    return '$provider，无法搜索。重试';
  }

  @override
  String searchChipLabelCutShortRetry(String provider, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '目前 $count 个结果',
    );
    return '$provider，$_temp0。重试';
  }

  @override
  String searchSectionResults(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个结果',
    );
    return '$_temp0';
  }

  @override
  String get searchTypeLive => '直播';

  @override
  String searchHitCaption(String type, String year) {
    return '$type · $year';
  }

  @override
  String get searchIdleTitle => '在你的供应商中搜索';

  @override
  String searchNoResultsFor(String query) {
    return '没有“$query”的搜索结果';
  }

  @override
  String get searchAllProviders => '在所有供应商中搜索';

  @override
  String get searchFailedTitle => '搜索出错';

  @override
  String get searchSuggestions => '搜索建议';

  @override
  String get searchClearRecents => '清除';

  @override
  String get searchClearRecentsTitle => '清除最近搜索？';

  @override
  String get searchClearRecentsBody => '“搜索”和“探索”中的最近搜索都会清除。';

  @override
  String searchFillSuggestion(String title) {
    return '将“$title”填入搜索框';
  }

  @override
  String get clearRecentSearches => '清除最近搜索';

  @override
  String get searchBackClears => '按返回键清除搜索';

  @override
  String get letterGridSpace => '空格';

  @override
  String get letterGridBackspace => '退格';

  @override
  String get letterGridKeyboard => '系统键盘';

  @override
  String get exploreFilters => '筛选';

  @override
  String exploreFiltersActive(int count) {
    return '筛选，已启用 $count 项';
  }

  @override
  String get exploreGenre => '类型';

  @override
  String get exploreYear => '年份';

  @override
  String get exploreRating => '评分';

  @override
  String get exploreTitleLanguage => '片名语言';

  @override
  String get exploreAnyGenre => '不限类型';

  @override
  String get exploreAnyYear => '不限年份';

  @override
  String get exploreAnyRating => '不限评分';

  @override
  String exploreRatingAtLeast(int rating) {
    return '$rating 星及以上';
  }

  @override
  String exploreLanguageChip(String language) {
    return '语言：$language';
  }

  @override
  String exploreTitleLanguageChip(String language) {
    return '片名：$language';
  }

  @override
  String get exploreClear => '清除';

  @override
  String get exploreDone => '完成';

  @override
  String get exploreRemoveFilter => '移除筛选条件';

  @override
  String get exploreTitleRomaji => '罗马字';

  @override
  String get exploreTitleNative => '原文';

  @override
  String get exploreTrendingTvShows => '热播剧集';

  @override
  String get exploreAiringToday => '今日播出';

  @override
  String get exploreAnimeTrending => '当前热门';

  @override
  String get exploreAnimeAiredRecently => '最近开播';

  @override
  String get exploreAnimeTopSeason => '本季最佳';

  @override
  String get exploreAnimeBestLastSeason => '上季最佳';

  @override
  String get exploreNeedsTmdbKey => '“探索”需要 TMDB 密钥';

  @override
  String get exploreNeedsTmdbKeyHint => '电影和剧集来自 TMDB。动漫和 Stremio 无需密钥。';

  @override
  String get exploreRowFailed => '无法加载此栏目';

  @override
  String get exploreLoadFailed => '无法加载“探索”';

  @override
  String exploreRated(String score) {
    return '★ $score';
  }

  @override
  String get titleTmdbUnreachable => '无法连接 TMDB，因此无法查找来源';

  @override
  String get sourcesCached => '云端缓存';

  @override
  String get sourcesOpensApp => '外部应用';

  @override
  String get libraryHistory => '历史';

  @override
  String get libraryNoDownloadsHint => '下载的电影和剧集可在这里播放，离线也能看。';

  @override
  String get libraryNoBookmarks => '暂无收藏';

  @override
  String get libraryNoBookmarksHint => '在作品详情页加入收藏后，会显示在这里。';

  @override
  String get libraryNoHistory => '这里还没有内容';

  @override
  String get libraryNoHistoryHint => '你看过的内容会显示在这里。';

  @override
  String get libraryDownloadsFailed => '无法加载下载内容';

  @override
  String get libraryBookmarksFailed => '无法加载收藏';

  @override
  String get libraryHistoryFailed => '无法加载历史';

  @override
  String get bookmark => '收藏';

  @override
  String get settingsFullScreenLine => '应用占满整个屏幕，播放器使用电视布局，适合连接电视的电脑。';

  @override
  String get settingsGeneralLine => '语言、启动页、观看历史';

  @override
  String get settingsSystemDefault => '跟随系统';

  @override
  String get settingsWatchHistoryOn => '用于“继续观看”';

  @override
  String get searchChipSiteCheck => '待验证';

  @override
  String searchChipLabelSiteCheck(String provider) {
    return '$provider，正在等待人机验证';
  }

  @override
  String get searchCheckStateChecking => '正在自动验证…';

  @override
  String get searchCheckStateOpening => '正在打开验证…';

  @override
  String get sourcesOpen => '打开';

  @override
  String get sourcesPeerToPeer => 'P2P';

  @override
  String extensionFailedBlocked(String host) {
    return '$host 拦截了此连接；请关闭 VPN 后重试';
  }

  @override
  String extensionFailedHttp(String host, String status) {
    return '$host 返回错误 $status';
  }

  @override
  String get extensionNotHandled => '不支持此类作品';

  @override
  String sourcesOfSystem(String system) {
    return '$system 来源';
  }

  @override
  String get sourcesAsking => '正在查询附加组件…';

  @override
  String get sourcesSearchingLinks => '正在搜索来源…';

  @override
  String sourcesFromAddons(int links, int addons) {
    String _temp0 = intl.Intl.pluralLogic(
      links,
      locale: localeName,
      other: '$links 个来源',
    );
    String _temp1 = intl.Intl.pluralLogic(
      addons,
      locale: localeName,
      other: '$addons 个附加组件',
    );
    return '$_temp0，来自 $_temp1';
  }

  @override
  String sourcesFound(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '找到 $count 个来源',
    );
    return '$_temp0';
  }

  @override
  String sourcesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个来源',
    );
    return '$_temp0';
  }

  @override
  String sourcesCountUnavailable(int count, int unavailable) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个来源',
    );
    return '$_temp0，$unavailable 个不可用';
  }

  @override
  String sourcesWorking(int count) {
    return '$count 个可用';
  }

  @override
  String sourcesWorkingUnavailable(int working, int unavailable) {
    return '$working 个可用，$unavailable 个不可用';
  }

  @override
  String sourcesUnavailable(int count) {
    return '$count 个不可用';
  }

  @override
  String get sourcesTopPick => '首选';

  @override
  String sourcesReady(int count) {
    return '可播放（$count）';
  }

  @override
  String get sourcesTested => '已检测';

  @override
  String get sourcesDirect => '直链';

  @override
  String get sourcesNoneForTitle => '没有此作品的来源';

  @override
  String get sourcesWaiting => '等待中…';

  @override
  String sourcesBlocked(int status) {
    return '被拦截（$status）';
  }

  @override
  String sourcesNotFound(int status) {
    return '未找到（$status）';
  }

  @override
  String get sourcesUnreachable => '无法连接';

  @override
  String get sourcesTimedOut => '已超时';

  @override
  String get sourcesClearFilters => '清除筛选';

  @override
  String get sourcesEmptyNoneOn => '没有启用任何能查找来源的附加组件或刮削器。请在“扩展”中添加。';

  @override
  String get sourcesEmptyNoId => '此作品没有 TMDB 或 IMDb ID，因此无法查找来源';

  @override
  String get sourcesEmptyNotHandledAddons => '你的附加组件都没有此类作品的来源。';

  @override
  String get sourcesEmptyNotHandledScrapers => '你的刮削器都没有此类作品的来源。';

  @override
  String get sourcesEmptyNotHandledBoth => '你的附加组件和刮削器都没有此类作品的来源。';

  @override
  String get sourcesEmptyNothingFoundAddons => '没有附加组件返回此作品的来源。';

  @override
  String get sourcesEmptyNothingFoundBoth => '没有附加组件或刮削器返回此作品的来源。';

  @override
  String get sourcesEmptyAllFailedAddons => '所有附加组件都失败了。请检查网络连接或更新附加组件。';

  @override
  String get sourcesEmptyAllFailedBoth => '所有附加组件和刮削器都失败了。请检查网络连接或更新扩展。';

  @override
  String sourcesEmptySomeFailedAddons(int failed, int total) {
    return '未找到来源。$total 个附加组件中有 $failed 个失败。';
  }

  @override
  String sourcesEmptySomeFailedBoth(int failed, int total) {
    return '未找到来源。$total 个附加组件和刮削器中有 $failed 个失败。';
  }

  @override
  String get bookmarkRemoved => '已取消收藏';

  @override
  String get libraryUndo => '撤销';

  @override
  String get libraryCantOpen => '无法从这里打开此作品。';

  @override
  String get libraryRemoveFailed => '无法移除，请重试。';

  @override
  String get libraryStillLoading => '扩展仍在加载，请稍后重试。';

  @override
  String get historyTitle => '观看历史';

  @override
  String get historyOff => '观看历史已关闭，不会添加新内容。';

  @override
  String get libraryDownloadQueue => '下载队列';

  @override
  String get libraryInProgress => '进行中';

  @override
  String libraryCountDownloading(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString 个下载中';
  }

  @override
  String libraryCountQueued(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString 个排队中';
  }

  @override
  String libraryCountWaiting(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString 个等待中';
  }

  @override
  String libraryCountPaused(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString 个已暂停';
  }

  @override
  String libraryCountFailed(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString 个失败';
  }

  @override
  String libraryCountDone(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString 个已完成';
  }

  @override
  String get libraryStatusQueued => '排队中';

  @override
  String get libraryStatusStarting => '正在开始';

  @override
  String get libraryStatusWaiting => '等待中';

  @override
  String get libraryReasonNoSpace => '空间不足';

  @override
  String get libraryReasonConnection => '连接已断开';

  @override
  String get libraryReasonNoAccess => '没有文件夹访问权限';

  @override
  String get libraryReasonLink => '链接已失效';

  @override
  String get libraryReasonNoLink => '未找到来源';

  @override
  String get libraryFindsLink => '正在查找新链接';

  @override
  String get libraryReasonUnsupported => '此类内容无法保存';

  @override
  String get libraryFileGone => '未找到文件。文件已移动或删除。';

  @override
  String get libraryFileOutOfReach => '无法访问其文件夹。存储卡或驱动器是否已连接？';

  @override
  String libraryEpisodeNamed(String number, String name) {
    return '$number：$name';
  }

  @override
  String get libraryShowEpisodes => '显示各集';

  @override
  String get libraryHideEpisodes => '隐藏各集';

  @override
  String libraryArrived(String received, String total) {
    return '$received / $total';
  }

  @override
  String libraryArrivedAbout(String received, String total) {
    return '$received / 约 $total';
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
    return '约 $size';
  }

  @override
  String get settingsGroupPreferences => '偏好设置';

  @override
  String get settingsGroupApp => '应用';

  @override
  String get settingsSkystreamLine => '存储库及其扩展';

  @override
  String get settingsNuvioLine => '查找来源的刮削器';

  @override
  String get settingsStremioLine => '目录、来源和字幕';

  @override
  String get settingsAppLine => '开发者选项';

  @override
  String get settingsAboutLine => '开发者、社区、版本';

  @override
  String get settingsNotSaved => '无法保存此更改，仅在关闭应用前有效。';

  @override
  String get settingsSkystream => 'SkyStream 供应商';

  @override
  String get settingsApp => '应用数据与开发者';

  @override
  String sourceNumber(int number) {
    return '来源 $number';
  }

  @override
  String get librarySelect => '选择';

  @override
  String librarySelectedCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '已选择 $countString 个';
  }

  @override
  String librarySelectedOf(int selected, int count) {
    final intl.NumberFormat selectedNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String selectedString = selectedNumberFormat.format(selected);
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '已选择 $selectedString 个，共 $countString 个';
  }

  @override
  String get librarySelectAll => '全选';

  @override
  String get libraryDeselectAll => '取消全选';

  @override
  String get libraryCancelSelection => '取消选择';

  @override
  String get librarySelectDone => '完成';

  @override
  String get libraryDeleteSelected => '删除所选';

  @override
  String libraryDeleteCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '删除 $countString 个';
  }

  @override
  String get libraryDeleteOne => '删除此下载？';

  @override
  String libraryDeleteEpisodes(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '删除 $countString 集？',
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
      other: '删除 $countString 个下载？',
    );
    return '$_temp0';
  }

  @override
  String libraryDeleteOneBody(String name) {
    return '将从此设备中删除“$name”。';
  }

  @override
  String libraryDeleteManyBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '这些文件将从此设备中删除。',
      one: '此文件将从此设备中删除。',
    );
    return '$_temp0';
  }

  @override
  String libraryDeleteFrees(String size) {
    return '可释放 $size。';
  }

  @override
  String libraryDeletePartBody(String name) {
    return '将删除“$name”已下载的部分。';
  }

  @override
  String libraryDeletePartsBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '将删除这些下载中已接收的部分。',
      one: '将删除此下载中已接收的部分。',
    );
    return '$_temp0';
  }

  @override
  String get libraryRemoveQuestion => '从列表中移除？';

  @override
  String libraryRemoveGone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '文件已不存在。',
    );
    return '$_temp0';
  }

  @override
  String libraryRemoveOutOfReach(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '目前无法访问文件，因此文件会留在原处。',
    );
    return '$_temp0';
  }

  @override
  String libraryRefusedOne(String name) {
    return '无法删除“$name”';
  }

  @override
  String libraryRefusedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '无法删除 $count 个下载',
    );
    return '$_temp0';
  }

  @override
  String libraryRefusedBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '文件会留在原处。仅从列表中移除？',
    );
    return '$_temp0';
  }

  @override
  String get libraryKeep => '保留';

  @override
  String libraryStayOutOfReach(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个下载保留在列表中。目前无法访问其文件夹。',
    );
    return '$_temp0';
  }

  @override
  String libraryStayRefused(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个下载无法删除，仍保留在列表中。',
    );
    return '$_temp0';
  }

  @override
  String get libraryRemoveLater => '目前还无法移除，请稍后重试。';

  @override
  String get libraryDeleted => '已删除';

  @override
  String get libraryCancelDownload => '中止下载';

  @override
  String get libraryCancelQuestion => '中止此下载？';

  @override
  String libraryCancelBody(String size) {
    return '将删除已下载的 $size。';
  }

  @override
  String get libraryDownloadFailed => '下载失败';

  @override
  String libraryStartFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '无法开始 $count 个下载，请重试。',
    );
    return '$_temp0';
  }

  @override
  String get libraryQueuedHint => '其他下载完成后开始。';

  @override
  String get libraryWaits => '会自动继续。';

  @override
  String get libraryWaitsNetwork => '无网络连接，会自动继续。';

  @override
  String get libraryWaitsBusy => '网站繁忙，会自动继续。';

  @override
  String get libraryOnlyWhileOpen => '仅在 SkyStream 打开时下载。';

  @override
  String get libraryReasonTooLarge => '此驱动器无法保存超过 4 GB 的文件';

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
    return '$hours 小时 $minutes 分钟';
  }

  @override
  String libraryTimeMinutes(String minutes) {
    return '$minutes 分钟';
  }

  @override
  String get libraryTimeSoon => '不到 1 分钟';

  @override
  String get libraryPauseAll => '全部暂停';

  @override
  String get libraryResumeAll => '全部恢复';

  @override
  String get libraryDownloadAgain => '重新下载';

  @override
  String get libraryWaitingNetwork => '无网络连接';

  @override
  String get libraryWaitingBusy => '网站繁忙';

  @override
  String libraryTimeLeft(String time) {
    return '剩余：$time';
  }

  @override
  String get playerReasonUnsupported => '此设备无法播放这类来源';

  @override
  String get homePreviousSlide => '上一张';

  @override
  String get homeNextSlide => '下一张';

  @override
  String get bookmarkAdded => '已加入收藏';

  @override
  String syncedRemoved(String title) {
    return '已从 Trakt 中移除“$title”';
  }

  @override
  String get exploreSource => '“探索”的内容';

  @override
  String get exploreSourceMovies => '电影和剧集';

  @override
  String get exploreSourceMoviesFrom => '来自 TMDB 的电影和剧集';

  @override
  String get exploreSourceAnimeFrom => '来自 AniList 的动漫';

  @override
  String exploreSourceNamed(String source) {
    return '“探索”的内容：$source';
  }

  @override
  String get exploreFilterOn => '已设置筛选';

  @override
  String get searchProvidersNone => '没有匹配的供应商';

  @override
  String get homeRefresh => '刷新';

  @override
  String get exploreHeroFailed => '无法加载这些作品';

  @override
  String get exploreNothingMatches => '没有符合筛选条件的内容';

  @override
  String get exploreNothingHere => '目前没有内容';

  @override
  String get settingsGroupAccounts => '账户与网络';

  @override
  String get settingsLinkElsewhere => '请在手机或电脑上打开此地址';

  @override
  String get settingsLinkNotOpened => '无法打开此地址';

  @override
  String libraryEpisodeVoice(String episode, String voice) {
    return '$episode（$voice）';
  }

  @override
  String titleEpisodeNumber(int number) {
    return '第 $number 集';
  }

  @override
  String get titleEpisodeNoName => '单集';

  @override
  String titleEpisodesInRange(String range) {
    return '第 $range 集';
  }

  @override
  String titleSpokenRating(String score) {
    return '评分 $score';
  }

  @override
  String titleSpokenMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 分钟',
    );
    return '$_temp0';
  }

  @override
  String titleSpokenMinutesLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '剩余 $count 分钟',
    );
    return '$_temp0';
  }

  @override
  String titlePlayerNotInstalled(String player) {
    return '未安装 $player，已改用内置播放器播放。';
  }

  @override
  String titlePlayerFailed(String player) {
    return '$player 无法打开此内容，已改用内置播放器播放。';
  }

  @override
  String titlePlayerMayFail(String player) {
    return '$player 可能无法播放此内容。';
  }

  @override
  String get sourcesRefresh => '刷新';

  @override
  String get sourcesDetails => '详情';

  @override
  String get sourcesDetailsHide => '收起';

  @override
  String sourcesStatusAddons(int count) {
    return '附加组件状态 · $count';
  }

  @override
  String sourcesStatusScrapers(int count) {
    return 'Nuvio 刮削器 · $count';
  }

  @override
  String sourcesStatusBoth(int count) {
    return '附加组件和刮削器 · $count';
  }

  @override
  String sourcesTriedIds(String ids) {
    return '已尝试的 ID：$ids';
  }

  @override
  String get sourcesCopy => '复制';

  @override
  String get sourcesCopied => '诊断信息已复制';

  @override
  String get sourcesWhy => '为什么？';

  @override
  String get sourcesNoLink => '此来源没有可用的链接。';

  @override
  String sourcesOpenFailed(String name) {
    return '无法打开 $name。';
  }

  @override
  String get seasonSpecials => '特别篇';

  @override
  String get libraryNoticeRunning => '下载中';

  @override
  String get libraryNoticeFinished => '已下载';

  @override
  String get libraryNoticeStopped => '已停止。打开 SkyStream 可继续。';

  @override
  String playerNameAndState(String name, String state) {
    return '$name：$state';
  }

  @override
  String get watchParty => '观影派对';

  @override
  String get partyStart => '发起观影派对';

  @override
  String get partyAbout => '每个人都用自己的扩展播放，大家的进度和暂停保持同步，还能一起聊天。';

  @override
  String get partyCode => '邀请码';

  @override
  String get partyShare => '分享';

  @override
  String partyInvitation(String title, String code) {
    return '来 SkyStream 和我一起看 $title 吧。打开“设置”，选择“用邀请码加入”，然后输入 $code。';
  }

  @override
  String get partyHere => '当前成员';

  @override
  String get partyInvite => '邀请';

  @override
  String get partyChat => '聊天';

  @override
  String partyYou(String name) {
    return '$name（你）';
  }

  @override
  String get partyGuest => '访客';

  @override
  String get partyHost => '发起人';

  @override
  String get partyReady => '已就绪';

  @override
  String get partyLooking => '正在查找来源';

  @override
  String get partyNoSource => '未找到来源';

  @override
  String get partyAway => '暂时离开';

  @override
  String get partyTogether => '一起开始';

  @override
  String get partyHostStarts => '影片由发起人开始播放。';

  @override
  String get partyComeBack => '回到影片';

  @override
  String get partyMissing => '你的扩展都没有找到这部影片。请自己选择一个来源，之后会与其他人同步播放。';

  @override
  String get partyByHand => '选择一个来源，即可与其他人同步播放。';

  @override
  String get partyEveryone => '所有人都能暂停';

  @override
  String get partyLeave => '离开观影派对';

  @override
  String get partyName => '你的名字';

  @override
  String get partyJoin => '用邀请码加入';

  @override
  String get partyJoinLine => '加入别人发起的观影派对，一起观看';

  @override
  String get partyJoinNow => '加入';

  @override
  String get partyCodeWrong => '邀请码由 8 位字母和数字组成。';

  @override
  String get partyConnecting => '正在连接…';

  @override
  String get partyAgain => '正在重新连接…';

  @override
  String get partyNotThere => '找不到使用此邀请码的观影派对，它可能已经结束。';

  @override
  String get partyFull => '此观影派对人数已满。';

  @override
  String get partyTooMany => '尝试次数过多。请 1 小时后再试。';

  @override
  String get partyClosed => '观影派对目前不可用。请稍后再试。';

  @override
  String get partyOffline => '无法连接到观影派对。请检查网络连接。';

  @override
  String get partyOver => '观影派对已结束。';

  @override
  String get partyMessage => '消息';

  @override
  String get partySend => '发送';

  @override
  String get partyNoMessages => '还没有消息';

  @override
  String partyPaused(String name) {
    return '$name 为所有人暂停了播放';
  }

  @override
  String get partyYouPaused => '你为所有人暂停了播放';

  @override
  String partyWaitingFor(String name) {
    return '正在等待 $name';
  }

  @override
  String partyWaitingForMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '正在等待 $count 人',
    );
    return '$_temp0';
  }

  @override
  String partyPeople(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '当前有 $count 位成员',
    );
    return '$_temp0';
  }

  @override
  String get partyOnlyHostPauses => '只有发起人可以暂停';

  @override
  String get partyOnlyHostJumps => '只有发起人可以快进或快退';

  @override
  String get partyOnlyHostPicks => '只有发起人可以选择播放内容';

  @override
  String get partyGoesOn => '你仍在观影派对中。';

  @override
  String partySwitch(String title) {
    return '改看 $title';
  }

  @override
  String get partyNoSwitch => '目前无法选择其他影片。';

  @override
  String playerOptionsSubtitles(String track) {
    return '选项，字幕：$track';
  }

  @override
  String get playerSeekBar => '进度条';

  @override
  String playerSpokenHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 小时',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 分钟',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 秒',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenPlace(String time, String length) {
    return '$time，共 $length';
  }

  @override
  String get playerShowControls => '显示控制按钮';

  @override
  String get playerNextEpisode => '下一集';

  @override
  String playerNextEpisodeIn(int count) {
    return '$count 秒后播放下一集';
  }

  @override
  String playerNextStartsAfter(int count) {
    return '$count 秒后自动播放';
  }

  @override
  String playerNextSkips(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '将跳过 $count 集动画原创内容',
    );
    return '$_temp0';
  }

  @override
  String get settingsNotSavedUndone => '无法保存此更改。';

  @override
  String get settingsPlayerLine => '手势、播放、画质、按钮';

  @override
  String get settingsPlayerGestures => '触摸手势';

  @override
  String get settingsPlayerPlayback => '播放';

  @override
  String get settingsPlayerControls => '按钮';

  @override
  String get settingsMaximumVolume => '最大音量';

  @override
  String settingsVolumeLouder(int percent) {
    return '$percent% · 高于原始音量';
  }

  @override
  String settingsVolumeNoBoost(int percent) {
    return '$percent% · 不增强';
  }

  @override
  String get settingsMaximumVolumeHelp =>
      '超过 100% 后，播放器会让声音比原始录音更大。声音小的影片会更响，声音大的可能失真。';

  @override
  String get settingsQualityFilter => '画质筛选模式';

  @override
  String get settingsQualityFilterAll => '全部显示（仅排序）';

  @override
  String get settingsQualityFilterAllLine => '来源按画质偏好排序，不隐藏任何来源。';

  @override
  String get settingsQualityFilterHideBelow => '隐藏低于偏好的来源';

  @override
  String get settingsQualityFilterHideBelowLine =>
      '仅显示不低于偏好画质的来源。如果没有符合条件的来源，则显示全部。';

  @override
  String get settingsQualityFilterHideAbove => '隐藏高于偏好的来源';

  @override
  String get settingsQualityFilterHideAboveLine =>
      '仅显示不高于偏好画质的来源（省流量模式）。如果没有符合条件的来源，则显示全部。';

  @override
  String get settingsQualityFilterNote => '此筛选以视频质量偏好（Wi-Fi 或移动网络）中选择的画质为界线。';

  @override
  String get settingsSubtitlesLine => '默认字幕、大小、颜色、位置';

  @override
  String get settingsSubtitlesAppearance => '外观';

  @override
  String get settingsSubtitlesPreview => '字幕预览';

  @override
  String get settingsNetworkLine => '加密 DNS、GitHub 代理';

  @override
  String get settingsDnsLine => '通过加密连接查询网站地址，适用于整个应用及其扩展。';

  @override
  String settingsDnsSilent(String service) {
    return '$service · 无响应，正在使用设备的 DNS';
  }

  @override
  String get settingsDnsAddressNeeded => '请输入以 https:// 开头的地址';

  @override
  String settingsDnsNoAnswer(String host) {
    return '$host 无响应。';
  }

  @override
  String settingsDnsNotDns(String host) {
    return '$host 有响应，但不是 DoH 服务器。';
  }

  @override
  String settingsDnsRefused(String host) {
    return '$host 拒绝响应此应用。';
  }

  @override
  String settingsDnsBlocksAds(String host) {
    return '$host · 拦截广告';
  }

  @override
  String get settingsSaveAnyway => '仍要保存';

  @override
  String get libraryFolder => '下载位置';

  @override
  String get libraryFolderUsual => '此设备的“下载”文件夹';

  @override
  String get libraryFolderOther => '其他文件夹';

  @override
  String get libraryFolderOtherHint => '位于存储卡、驱动器或其他位置';

  @override
  String get libraryFolderNote => '视频会保存到其中名为 Skystream 的文件夹。已下载的内容会留在原处。';

  @override
  String get libraryFolderTrying => '正在检查应用能否保存到此文件夹…';

  @override
  String get libraryFolderFull => '该文件夹没有剩余空间。';

  @override
  String get libraryFolderNotAllowed => '应用无权保存到该文件夹。你可以在设备的设置中更改。';

  @override
  String get libraryFolderUnwritable => '应用无法保存到该文件夹，请选择其他文件夹。';

  @override
  String get libraryFolderGone => '无法访问该文件夹。驱动器或存储卡是否仍连接着？';

  @override
  String get libraryFolderNoWindow => '此设备无法选择文件夹。';

  @override
  String get libraryParallel => '同时下载数';

  @override
  String libraryParallelCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '每次 $count 个',
    );
    return '$_temp0';
  }

  @override
  String get libraryConnections => '每个下载的连接数';

  @override
  String libraryConnectionsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个连接',
    );
    return '$_temp0';
  }

  @override
  String get libraryConnectionsNote => '连接越多可能越快。有些网站只允许一个连接。';

  @override
  String get searchMoviesAndShows => '电影和剧集';

  @override
  String searchIn(String what) {
    return '搜索范围：$what';
  }

  @override
  String searchStatusProviders(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个供应商',
    );
    return '$_temp0';
  }

  @override
  String searchStatusAnswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个已响应',
    );
    return '$_temp0';
  }

  @override
  String searchStatusAllAnswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '全部已响应',
      one: '已响应',
    );
    return '$_temp0';
  }

  @override
  String searchStatusFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个失败',
    );
    return '$_temp0';
  }

  @override
  String searchStatusSiteChecks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个待验证',
    );
    return '$_temp0';
  }

  @override
  String get searchOneSearching => '正在搜索…';

  @override
  String get searchOneSiteCheck => '正在等待人机验证';

  @override
  String searchOneSoFar(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '目前 $count 个结果',
    );
    return '$_temp0';
  }

  @override
  String get gridAddonGone => '此附加组件已停用或已卸载';

  @override
  String get gridManageAddons => '管理附加组件';

  @override
  String get exploreSourceStremioFrom => '来自附加组件的目录';

  @override
  String get exploreStremio => '探索 Stremio';

  @override
  String exploreAddonCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个附加组件',
    );
    return '$_temp0';
  }

  @override
  String exploreCatalogCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个目录',
    );
    return '$_temp0';
  }

  @override
  String get exploreNoStreams => '你的附加组件都不提供来源。请安装能提供来源的附加组件，才能播放。';

  @override
  String get exploreNoAddons => '暂无附加组件';

  @override
  String get exploreNoAddonsHint => '安装 Cinemeta 以获取目录，再安装能提供来源的附加组件。';

  @override
  String get exploreNoCatalogs => '没有可浏览的目录';

  @override
  String get exploreNoCatalogsHint => '你的附加组件都不提供目录，Cinemeta 可以提供。';

  @override
  String get exploreCatalogsEmpty => '目录目前是空的';

  @override
  String get exploreSearchNone => '未找到结果';

  @override
  String get exploreSearchNoneHint => '请尝试其他片名，或检查输入是否有误。';

  @override
  String homeCheckRunning(String site) {
    return '正在自动处理 $site 的人机验证…';
  }

  @override
  String get playerPlaysFromStartOnly => '此来源不支持快进/快退，只能从头播放。';

  @override
  String get playerMinuteMissing => '此视频缺少约 1 分钟的内容。';

  @override
  String get playerSubtitlesNotLoaded => '无法加载这些字幕。';

  @override
  String get playerAudioNotPlayable => '无法播放该音轨。';

  @override
  String get playerReasonUndecodable => '此设备无法播放这种视频格式';

  @override
  String get settingsDefaultPlayerNote => '其他播放器需要事先安装。在其中观看的内容不会加入观看历史。';

  @override
  String get settingsLinkQrCode => '此地址的二维码';

  @override
  String get accountSubtitleServices => '字幕服务';

  @override
  String get accountBuiltIn => '内置，无需账户';

  @override
  String get accountOwnKey => '你自己的 API 密钥';

  @override
  String get accountKeySaved => 'API 密钥已保存';

  @override
  String get accountNotSet => '未设置';

  @override
  String accountSignedInAs(String name) {
    return '已登录：$name';
  }

  @override
  String accountSetUp(String service) {
    return '$service 已设置完成。';
  }

  @override
  String get accountKeyOptional => 'API 密钥（可选）';

  @override
  String get accountKeyNeeded => '请输入 API 密钥。';

  @override
  String get accountBothOrNeither => '用户名和密码需同时填写，或都留空。';

  @override
  String get accountShowPassword => '显示密码';

  @override
  String get accountCreate => '创建账户';

  @override
  String get accountGetKey => '获取密钥';

  @override
  String get accountSubDlFetch => '或登录以自动获取密钥。密码不会保存。';

  @override
  String accountKeyUnknown(String service) {
    return '$service 无法识别此密钥。请从账户中重新复制。';
  }

  @override
  String accountSignInRefused(String service) {
    return '$service 不接受此用户名或密码。';
  }

  @override
  String accountWithoutKey(String service) {
    return '此 $service 账户还没有密钥。请在其网站上创建。';
  }

  @override
  String accountNoAnswer(String service) {
    return '无法连接 $service。请检查网络连接。';
  }

  @override
  String accountPause(String service) {
    return '$service 提示请求过多。请稍后重试。';
  }

  @override
  String accountPauseMinutes(String service, int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: '$service 提示请求过多。请在 $minutes 分钟后重试。',
    );
    return '$_temp0';
  }

  @override
  String accountBlocked(String service) {
    return '$service 返回的是网页而不是数据，可能是你的网络或人机验证拦截了请求。请换用其他网络。';
  }

  @override
  String accountBlockedTryDns(String service) {
    return '$service 返回的是网页而不是数据，可能是你的网络或人机验证拦截了请求。请换用其他网络，或在“设置 › 网络”中开启“加密 DNS（DoH）”。';
  }

  @override
  String accountUnreadable(String service) {
    return 'SkyStream 无法识别 $service 的响应。';
  }

  @override
  String get accountUnprotected =>
      '这台电脑的安全存储无法保存 SkyStream 的登录信息。登录信息会保存在应用自己的设置文件中，其他程序可以读取。';

  @override
  String get settingsIntegrations => '集成与元数据';

  @override
  String get settingsIntegrationsLine => 'TMDB 密钥、跳过按钮';

  @override
  String get settingsMetadata => '元数据';

  @override
  String get settingsSkipping => '跳过按钮';

  @override
  String get settingsAnimeSkip => 'AnimeSkip';

  @override
  String get settingsAnimeSkipLine => '查找动漫的片头和片尾 · 测试版';

  @override
  String get settingsIntroDb => 'IntroDB';

  @override
  String get settingsIntroDbLine => '查找剧集的片头 · 测试版';

  @override
  String get accountTmdbKey => 'TMDB API 密钥';

  @override
  String get accountTmdbNuvio => '正在使用 Nuvio 的密钥';

  @override
  String get accountTmdbMissing => '未设置。“探索”和海报需要密钥。';

  @override
  String get accountTmdbHelp => '“探索”中的电影和剧集、海报以及简介来自 TMDB。你可以免费申请自己的密钥。';

  @override
  String get accountTmdbLongToken => '这是 TMDB 的长访问令牌。请改为复制较短的 API 密钥。';

  @override
  String get accountTmdbEnter => '输入 TMDB 密钥';

  @override
  String get accountNuvioTmdbKey => '移除 Nuvio 的 TMDB 密钥';

  @override
  String get accountNuvioTmdbKeyLine => '之前为 Nuvio 插件保存';

  @override
  String get accountNuvioTmdbRemove => '移除 Nuvio 的 TMDB 密钥？';

  @override
  String get accountNuvioTmdbRemoveBody => '之后，Nuvio 插件会与应用的其他部分使用相同的密钥。';

  @override
  String accountSignInEnded(String service) {
    return '$service 的登录已失效。';
  }

  @override
  String get accountSignInAgain => '请在“设置 › 账户”中重新登录。';

  @override
  String get accountTrakt => 'Trakt';

  @override
  String get accountSimkl => 'Simkl';

  @override
  String get accountMyAnimeList => 'MyAnimeList';

  @override
  String get accountAniList => 'AniList';

  @override
  String get accountTracking => '进度同步';

  @override
  String get accountSectionLine => '字幕、进度同步、Debrid 等';

  @override
  String get accountConnected => '已连接';

  @override
  String get accountNotConnected => '未连接';

  @override
  String get accountEnded => '登录已失效，请重新登录。';

  @override
  String get accountStuck => 'SkyStream 无法读取登录信息。请重试，或重新登录。';

  @override
  String get accountStuckKeyring => 'SkyStream 无法读取登录信息。请解锁密钥环，或重新登录。';

  @override
  String accountConnect(String service) {
    return '连接 $service';
  }

  @override
  String accountCodeHelpOpen(String service) {
    return '打开 $service 的页面并授权 SkyStream。代码会自动填好。';
  }

  @override
  String get accountCodeHelpScan => '或用手机扫描二维码。';

  @override
  String get accountCodeHelpTv => '用手机扫描二维码，或在任意设备上打开该地址并输入代码，然后授权 SkyStream。';

  @override
  String accountCodeOpen(String site) {
    return '打开 $site';
  }

  @override
  String get accountCodeCopy => '复制代码';

  @override
  String get accountCodeAsking => '正在获取代码…';

  @override
  String accountCodeWaiting(String service) {
    return '正在等待 $service…';
  }

  @override
  String accountCodeTrying(String service) {
    return '无法连接 $service，正在重试…';
  }

  @override
  String accountCodeNoBrowser(String address) {
    return '未能打开浏览器。请在任意设备上打开 $address 并输入代码。';
  }

  @override
  String get accountCodeExpired => '代码已过期。';

  @override
  String get accountCodeNew => '获取新代码';

  @override
  String accountDeclined(String service) {
    return '你在 $service 上拒绝了授权。';
  }

  @override
  String accountReadOnly(String service) {
    return '$service 只授予了读取权限，因此无法发送任何内容。请同时允许 SkyStream 写入。';
  }

  @override
  String accountWrongApp(String service) {
    return '$service 不接受此版本的 SkyStream，更新应用或许能解决。';
  }

  @override
  String get accountNotKept => '此设备无法保存登录信息，因此未能连接你的账户。';

  @override
  String get accountNoOwnBrowser => 'SkyStream 自带的浏览器无法启动。';

  @override
  String get accountNoOwnBrowserWindows =>
      'SkyStream 自带的浏览器无法启动。在 Windows 10 上，需要 Microsoft 的 WebView2 Runtime。';

  @override
  String accountNotConnectedTitle(String service) {
    return '$service 账户连接失败';
  }

  @override
  String accountIsConnected(String service) {
    return '$service 已连接。';
  }

  @override
  String get accountDisconnect => '断开连接';

  @override
  String accountDisconnectAsk(String service) {
    return '断开与 $service 的连接？';
  }

  @override
  String accountDisconnectBody(String service) {
    return '你的观看记录会保留在 $service 上。';
  }

  @override
  String accountDisconnectWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '有 $count 条观看记录尚未发送，将会丢失。',
    );
    return '$_temp0';
  }

  @override
  String accountEndedTitle(String service) {
    return '$service 的登录已失效';
  }

  @override
  String accountStuckTitle(String service) {
    return 'SkyStream 无法读取 $service 的登录信息';
  }

  @override
  String accountRenewBody(String service) {
    return '重新登录即可继续同步观看记录。如果断开连接，已有的观看记录仍会保留在 $service 上。';
  }

  @override
  String accountRenewWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '有 $count 条观看记录尚未发送，断开连接后将会丢失。',
    );
    return '$_temp0';
  }

  @override
  String get accountRenew => '重新登录';

  @override
  String get playerTooHeavy => '此视频对这台设备要求过高。';

  @override
  String playerTooHeavyLighter(String options, String tab) {
    return '此视频对这台设备要求过高。可换用要求较低的：$options › $tab';
  }

  @override
  String get playerReasonNotSafe => '连接不安全，请检查设备的日期和时间';

  @override
  String get playerReasonLinkGone => '链接已失效';

  @override
  String get playerPanelSourceSoftware => '软件解码';

  @override
  String get playerPanelSourceChecked => '已通过人机验证';

  @override
  String get playerPanelAudioUnread => '无法读取音轨';

  @override
  String get playerPanelAudioDelayKept => '已为此作品记住';

  @override
  String get playerPanelTrackForced => '强制';

  @override
  String get playerPanelTrackSdh => 'SDH';

  @override
  String get playerPanelTrackCommentary => '主创评论';

  @override
  String get playerPanelSubtitleFailed => '无法加载 · 重试';

  @override
  String get playerPanelSubtitleUnread => '无法读取字幕';

  @override
  String get playerPanelSubtitleNoEpisode => '文件中没有这一集';

  @override
  String get playerPanelSubtitleNoPicker => '此设备没有可用于选择文件的应用';

  @override
  String get playerPanelSubtitleSecond => '第二字幕';

  @override
  String get playerSearchAllLanguages => '所有语言';

  @override
  String get playerStyleStyled => '特效字幕';

  @override
  String get playerStyleAsMade => '原始样式';

  @override
  String get playerStyleMine => '我的样式';

  @override
  String get playerStatsEngine => '引擎';

  @override
  String get playerStatsPicture => '画面';

  @override
  String get playerStatsVideo => '视频';

  @override
  String get playerStatsHardware => '硬解';

  @override
  String get playerStatsSoftware => '软解';

  @override
  String get playerStatsBuffer => '缓冲';

  @override
  String get playerStatsDropped => '丢帧';

  @override
  String get playerStatsRow => '播放统计信息';

  @override
  String get playerStatsRowLine => '在画面上显示解码器、码率、缓冲和丢帧数';

  @override
  String get playerSeekPicturesRow => '进度条预览图';

  @override
  String get playerSubtitleLanguageAuto => '使用应用的语言，没有时使用英语';

  @override
  String playerStartupTrying(String source) {
    return '正在尝试 $source';
  }

  @override
  String get playerStartupChecking => '正在检测来源…';

  @override
  String get playerStartupHeld => '选择来源';

  @override
  String get playerStartupChooseFile => '选择文件';

  @override
  String playerStartupFiles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个文件',
    );
    return '$_temp0';
  }

  @override
  String get playerStartupTryAgain => '重试';

  @override
  String get playerStartupElsewhere => '用其他播放器打开';

  @override
  String playerStartupElsewhereIn(String player) {
    return '用 $player 打开';
  }

  @override
  String playerStartupElsewhereLost(String player, String headers) {
    return '$player 无法发送此来源可能需要的 $headers。';
  }

  @override
  String playerStartupElsewhereOver(String player) {
    return '$player 会从头开始播放。';
  }

  @override
  String playerStartupElsewhereMissing(String player) {
    return '此设备上没有 $player。';
  }

  @override
  String playerStartupElsewhereFailed(String player) {
    return '$player 未能打开链接。';
  }

  @override
  String get nuvioSearchForStreams => '搜索来源';

  @override
  String get stremioSearchAddons => '查询 Stremio 附加组件';

  @override
  String sourcesDebridSending(String service) {
    return '正在将磁力链接发送到 $service…';
  }

  @override
  String get sourcesDebridReading => '正在读取种子内容…';

  @override
  String sourcesDebridPreparing(String service) {
    return '$service：准备中…';
  }

  @override
  String sourcesDebridFetching(String service, int percent) {
    return '$service：已下载 $percent%';
  }

  @override
  String get sourcesDebridUnlocking => '正在获取直链…';

  @override
  String get titleForgetFailed => '无法从历史中移除此作品';

  @override
  String get titleStillLoading => '仍在加载，比平时要久一些。';

  @override
  String get titleOpening => '正在打开…';

  @override
  String get titleBookmarked => '已收藏';

  @override
  String get titleNameCopied => '已复制到剪贴板';

  @override
  String titleRuntimeShort(int count) {
    return '$count 分钟';
  }

  @override
  String titleRuntimeHours(int hours) {
    return '$hours 小时';
  }

  @override
  String titleRuntimeLong(int hours, int minutes) {
    return '$hours 小时 $minutes 分钟';
  }

  @override
  String titleEpisodeOfSeason(int number, int season) {
    return '第 $season 季第 $number 集';
  }

  @override
  String get titleNextEpisode => '下一集';

  @override
  String titleAirsIn(String episode) {
    return '距$episode播出还有';
  }

  @override
  String get titleAiringNow => '正在播出';

  @override
  String titleDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days 天',
    );
    return '$_temp0';
  }

  @override
  String titleHours(int hours) {
    return '$hours 小时';
  }

  @override
  String get titleSortAscending => '各集排序：升序';

  @override
  String get titleSortDescending => '各集排序：降序';

  @override
  String titleSpokenRange(int from, int to) {
    return '第 $from 至 $to 集';
  }

  @override
  String titleChangeRange(String episodes) {
    return '$episodes，更改范围';
  }

  @override
  String titlePlaySpecial(String label, int episode) {
    return '$label特别篇 $episode';
  }

  @override
  String titleSpecialNumber(int episode) {
    return '特别篇 $episode';
  }

  @override
  String get titleMarkWatched => '标记为已观看';

  @override
  String get titleMarkUnwatched => '标记为未观看';

  @override
  String get titleMarkUpTo => '将本集及之前标记为已观看';

  @override
  String titleMarkedWatched(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已将 $countString 集标记为已观看',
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
      other: '已将 $countString 集标记为未观看',
    );
    return '$_temp0';
  }

  @override
  String titleUndoMarks(String what) {
    return '撤销：$what';
  }

  @override
  String titleUndoIsAbove(String what) {
    return '$what。可在各集上方撤销。';
  }

  @override
  String get titleMarksUndone => '已撤销';

  @override
  String get titleUndoFailed => '无法撤销，请重试。';

  @override
  String titleMarkNoSeason(String season) {
    return '无法加载“$season”，未做任何标记。';
  }

  @override
  String get titleMarksNotSaved => '无法保存，未做任何标记。';

  @override
  String titleLoadingSeason(String season) {
    return '正在加载“$season”…';
  }

  @override
  String get titleSelectEpisodes => '多选';

  @override
  String get titleSelectThis => '选择';

  @override
  String titleSelectedCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '已选择 $countString 集';
  }

  @override
  String get titleSelectAll => '全选';

  @override
  String titleSelectWhole(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '全部 $countString 集';
  }

  @override
  String get titleSelectSeasons => '所有季';

  @override
  String get titleStopSelecting => '退出选择';

  @override
  String get titleUnwatched => '未观看';

  @override
  String titleSelectNoSeason(String season) {
    return '无法加载“$season”，所选内容未增加。';
  }

  @override
  String get titleFiller => '动画原创';

  @override
  String get titleRecap => '总集篇';

  @override
  String get titleSkipFiller => '跳过动画原创集';

  @override
  String get titleSkipFillerLine => '动画原创集和总集篇';

  @override
  String get titleCast => '演员';

  @override
  String titleCastVoice(String name) {
    return '配音：$name';
  }

  @override
  String get titleTrailers => '预告片和花絮';

  @override
  String get titleTrailer => '预告片';

  @override
  String titleTrailerNumber(int number) {
    return '预告片 $number';
  }

  @override
  String titleSourcesHaving(int having, int asked) {
    String _temp0 = intl.Intl.pluralLogic(
      asked,
      locale: localeName,
      other: '$asked 个供应商',
    );
    return '$_temp0中有 $having 个提供';
  }

  @override
  String titleSourcesSearched(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已搜索 $count 个供应商',
    );
    return '$_temp0';
  }

  @override
  String titleSourcesUnanswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个供应商无响应',
    );
    return '$_temp0';
  }

  @override
  String get titleSourcesSearching => '正在你的供应商中搜索';

  @override
  String get titleMoreLikeThis => '相似推荐';

  @override
  String get nuvioChooseEpisode => '选集';

  @override
  String nuvioScraperCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个刮削器',
    );
    return '$_temp0';
  }

  @override
  String stremioSearchAddonsForEpisode(int season, int episode) {
    return '查询附加组件：S$season E$episode';
  }

  @override
  String stremioAddonCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个附加组件',
    );
    return '$_temp0';
  }

  @override
  String sourcesCountNotSaved(int count, int others) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个来源',
    );
    return '$_temp0，$others 个无法保存';
  }

  @override
  String get titleTorrentsStay => '在此设备上，种子由内置播放器播放。';

  @override
  String titleTorrentRefused(String player) {
    return '系统不允许 SkyStream 在 $player 播放时在后台运行，因此已改用内置播放器打开。';
  }

  @override
  String titleTorrentUnclear(String player) {
    return '此种子包含多个视频，而 $player 无法询问播放哪一个，因此已改用内置播放器打开。';
  }

  @override
  String get sourcesByHand => '手动搜索';

  @override
  String get sourcesByHandHelp => '输入片名或 TMDB ID。只会重新查询 Nuvio 刮削器。';

  @override
  String get sourcesByHandField => '片名或 TMDB ID';

  @override
  String get sourcesByHandNeedsKey => '没有 TMDB 密钥时只能使用 ID，例如 tmdb:603。';

  @override
  String get sourcesByHandImdbNeedsKey =>
      '使用 IMDb ID 需要 TMDB 密钥，使用 TMDB ID 则不需要。';

  @override
  String get sourcesByHandIsFilm => '该地址对应的是电影，而这是剧集。';

  @override
  String get sourcesByHandIsSeries => '该地址对应的是剧集，而这是电影。';

  @override
  String get sourcesByHandFailed => '无法查询 TMDB，但仍可使用 ID。';

  @override
  String sourcesByHandId(String id) {
    return 'TMDB ID $id';
  }

  @override
  String get sourcesByHandReset => '重置';

  @override
  String sourcesSearchingFor(String title) {
    return '正在搜索：$title';
  }

  @override
  String get titleFindStreams => '查看来源';

  @override
  String get titleDirectLinks => '更多来源';

  @override
  String get titleDirectFromScrapers => '按 TMDB ID 查找来源，最佳的排在最前。';

  @override
  String get titleDirectFromAddons => '来自你的附加组件，最佳的排在最前。';

  @override
  String get titleDirectFromBoth => '来自你的附加组件和刮削器，最佳的排在最前。';

  @override
  String get titleStreamsFromAddons => '来源由已启用的附加组件提供';

  @override
  String get titleNoAddonHasIt => '你的附加组件都没有此作品的来源。';

  @override
  String get titleNoDirectNotLinked => '此动漫未关联 TMDB，因此无法查找更多来源。';

  @override
  String get titleNoDirectNeedsKey => '应用没有 TMDB 密钥，因此无法查找更多来源。';

  @override
  String get titleNoDirectKeyRefused => 'TMDB 拒绝了密钥，因此无法查找更多来源。';

  @override
  String get titleNoDirectUnreachable => '无法连接 TMDB，因此无法查找更多来源。';

  @override
  String get titleDetailRelease => '上映时间';

  @override
  String get titleDetailAwards => '获奖情况';

  @override
  String get titleDetailAddon => '附加组件';

  @override
  String get titleDetailImdbId => 'IMDb ID';

  @override
  String get titleStatusRumored => '传闻中';

  @override
  String get titleStatusPlanned => '计划中';

  @override
  String get titleStatusInProduction => '制作中';

  @override
  String get titleStatusPostProduction => '后期制作';

  @override
  String get titleStatusReleased => '已上映';

  @override
  String get titleStatusReturning => '更新中';

  @override
  String get titleStatusEnded => '已完结';

  @override
  String get titleStatusPilot => '试播';

  @override
  String get titleStatusNotReleased => '尚未播出';

  @override
  String get titleStatusOnHiatus => '暂停更新';

  @override
  String titleCreditDirector(String names) {
    return '导演：$names';
  }

  @override
  String titleCreditCreator(String names) {
    return '主创：$names';
  }

  @override
  String titleCreditWriter(String names) {
    return '编剧：$names';
  }

  @override
  String titleNamesAndOthers(String names, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$names 和另外 $count 人',
    );
    return '$_temp0';
  }

  @override
  String get downloadIsQueued => '下载排队中';

  @override
  String get downloadIsStarting => '下载即将开始';

  @override
  String downloadIsRunning(String percent) {
    return '正在下载 $percent';
  }

  @override
  String get downloadIsPaused => '下载已暂停';

  @override
  String get downloadIsWaiting => '下载等待中';

  @override
  String downloadPercentSpoken(int percent) {
    final intl.NumberFormat percentNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String percentString = percentNumberFormat.format(percent);

    return '百分之 $percentString';
  }

  @override
  String get titleDetailWriter => '编剧';

  @override
  String get titleProduction => '制作公司';

  @override
  String titleTagline(String tagline) {
    return '“$tagline”';
  }

  @override
  String get titleSelectSource => '选择来源';

  @override
  String get titleDownloadChecking => '正在检查…';

  @override
  String get titleDownloadSizeUnknown => '大小未知';

  @override
  String get titleDownloadToUsual => '将保存到“下载”文件夹';

  @override
  String titleDownloadToFolder(String folder) {
    return '将保存到 $folder';
  }

  @override
  String get titleDownloadToApp => '将保存到 SkyStream 自己的文件夹';

  @override
  String get titleDownloadNone => '这些来源都无法保存。';

  @override
  String get titleDownloadBegun => '下载已开始';

  @override
  String titleDownloadMore(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '之后还有 $countString 集，使用与此类似的来源',
    );
    return '$_temp0';
  }

  @override
  String titleDownloadFirstOf(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '共 $countString 集，从本集开始';
  }

  @override
  String titleDownloadsBegun(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '正在下载 $countString 集',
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

    return '共 $totalString 集，只有 $countString 集加入了下载。';
  }

  @override
  String get titleDownloadOpenSettings => '打开系统设置';

  @override
  String get titleNoEpisodesNotLinked => '此动漫未关联 TMDB，因此无法列出各集。';

  @override
  String get titleNoEpisodesNeedsKey => '应用没有 TMDB 密钥，因此无法列出各集。';

  @override
  String get titleNoEpisodesKeyRefused => 'TMDB 拒绝了密钥，因此无法列出各集。';

  @override
  String get titleNoEpisodesUnreachable => '无法连接 TMDB，因此无法列出各集。';

  @override
  String get titleCopyOutOfReach => '无法访问已下载的文件。存储卡或驱动器是否已连接？';

  @override
  String get titleSelectEpisode => '选集';

  @override
  String get playerReasonLinkNotRenewed => '链接已过期且无法更新';

  @override
  String get extFilesMissing => '文件缺失';

  @override
  String get extFaultEmpty => '请输入地址或短代码';

  @override
  String get extFaultEmptyAddress => '请输入地址';

  @override
  String get extFaultBadAddress => '这既不是网址，也不是短代码';

  @override
  String get extFaultNoAddress => '这不是网址';

  @override
  String get extFaultUnknownCode => '没有存储库使用此短代码。请检查输入是否有误。';

  @override
  String get extFaultCodeServiceBusy => '短代码查询服务繁忙。请过一分钟重试，或直接输入存储库的地址。';

  @override
  String extFaultWebPage(String what) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': '该地址打开的是网页。附加组件自己的地址指向一个文件，通常是 manifest.json。',
      'other': '该地址打开的是网页。存储库自己的地址指向一个文件，通常以 .json 结尾。',
    });
    return '$_temp0';
  }

  @override
  String extFaultNotARepository(String what) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': '该地址有文件，但不是附加组件',
      'other': '该地址有文件，但不是存储库',
    });
    return '$_temp0';
  }

  @override
  String get extFaultBroken => '文件已损坏，无法读取，只能由维护者修复。';

  @override
  String get extFaultChangedKind => '此地址的内容与之前不同。请移除后重新添加。';

  @override
  String get extFollowAgain => '该地址现在是单个存储库，不再是存储库列表。请取消关注，然后重新添加。';

  @override
  String get extFaultEmptyList => '没有列出可安装的内容';

  @override
  String extFaultTooMany(String count) {
    return '列出的内容超出此应用的上限（最多 $count 个）';
  }

  @override
  String extFaultNoHost(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '找不到 $host。请检查网络连接和地址。',
      'other': '找不到该地址。请检查地址和网络连接。',
    });
    return '$_temp0';
  }

  @override
  String extFaultNoConnection(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '无法连接 $host。请检查网络连接，或稍后重试。',
      'other': '无法连接。请检查网络连接，或稍后重试。',
    });
    return '$_temp0';
  }

  @override
  String extFaultTimeout(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host 响应时间过长。请稍后重试。',
      'other': '响应时间过长。请稍后重试。',
    });
    return '$_temp0';
  }

  @override
  String extFaultInsecure(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '与 $host 的连接不安全。请检查设备的日期和时间。',
      'other': '连接不安全。请检查设备的日期和时间。',
    });
    return '$_temp0';
  }

  @override
  String extFaultGithubProxy(String reason) {
    return '$reason如果你所在的地区屏蔽了 GitHub，请开启“GitHub 代理”。';
  }

  @override
  String get extFaultNotFound => '该地址没有任何内容';

  @override
  String extFaultRefused(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host 拒绝响应此应用',
      'other': '拒绝响应此应用',
    });
    return '$_temp0';
  }

  @override
  String extFaultRateLimited(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host 提示请求过多。请几分钟后重试。',
      'other': '请求过多。请几分钟后重试。',
    });
    return '$_temp0';
  }

  @override
  String extFaultServerError(String known, String host, String number) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host 目前出现问题（错误 $number）。请稍后重试。',
      'other': '服务器目前出现问题（错误 $number）。请稍后重试。',
    });
    return '$_temp0';
  }

  @override
  String extFaultTooLarge(String size) {
    return '文件太大，无法加载（最大 $size）';
  }

  @override
  String get extFaultNoRoom => '存储库的总大小超出上限。请先移除一个。';

  @override
  String get extFaultBadDownload => '下载的文件已损坏';

  @override
  String get extFaultWrongPlugin => '下载的扩展与列出的不是同一个，因此未安装';

  @override
  String get extFaultNameClash => '已安装的某个扩展使用了相同的文件夹名称';

  @override
  String get extFaultReservedName => '名称与此应用自带的内容重复，因此无法安装';

  @override
  String get extFaultNoSpace => '此设备没有剩余空间';

  @override
  String get extFaultMemory => '需要的内存超出此设备的可用内存';

  @override
  String get extFaultHung => '已两次停止响应。应用下次启动时会再次尝试。';

  @override
  String get extFaultLoadFailed => '无法加载';

  @override
  String extFaultLoadFailedWhy(String words) {
    return '无法加载：$words';
  }

  @override
  String get playerPipRowOn => '离开应用时，视频会在小窗口中继续播放';

  @override
  String get playerPictureInPicture => '画中画';

  @override
  String get playerInPictureInPicture => '正在以画中画模式播放';

  @override
  String get playerBringPictureBack => '回到此处播放';

  @override
  String playerSpokenLeft(String time, String length) {
    return '剩余 $time，共 $length';
  }

  @override
  String get playerShowTimeLeft => '显示剩余时间';

  @override
  String get playerShowTimePlayed => '显示已播放时间';

  @override
  String get playerAutoplayNextTitle => '自动播放下一集';

  @override
  String get playerAutoplayNextOn => '一集结束后自动播放下一集';

  @override
  String get playerAutoplayNextOff => '只提示下一集，不自动播放';

  @override
  String get settingsSkipFillerLine => '播放动漫时会跳过动画原创集和总集篇';

  @override
  String get playerBufferLength => '缓冲时长';

  @override
  String playerBufferLengthUpTo(int minutes) {
    return '最长 $minutes 分钟';
  }

  @override
  String get playerBufferLengthNote => '缓冲越长，越能应对时断时续的网络。但受内存限制，画质越高，能缓冲的时间越短。';

  @override
  String playerBufferLengthUpToHls(int minutes) {
    return '最长 $minutes 分钟，HLS 视频最长 2 分钟';
  }

  @override
  String get playerDecoder => '解码器';

  @override
  String get playerDecoderAutoLine => '选用适合此设备的方式';

  @override
  String get playerDecoderDeviceFirst => '设备优先';

  @override
  String get playerDecoderDeviceFirstLine => '设备无法解码的内容由应用解码';

  @override
  String get playerDecoderAppFirst => '应用优先';

  @override
  String get playerDecoderAppFirstLine => '画面异常时可以试试，耗电更多';

  @override
  String get playerDecoderDeviceOnly => '仅设备';

  @override
  String get playerDecoderDeviceOnlyLine => '设备无法解码的内容不会播放';

  @override
  String get playerDecoderAppSound => '画面用设备，声音用应用';

  @override
  String get playerDecoderAppSoundLine => '没有声音或声音断续时可以试试';

  @override
  String get playerDecoderDeviceSound => '画面用设备，声音设备优先';

  @override
  String get playerDecoderDeviceSoundLine => '应用仅解码设备无法解码的声音';

  @override
  String get playerDecoderSwitchOn => '由显卡解码视频，更省电';

  @override
  String get playerDecoderSwitchOff => '由处理器解码视频，画面异常时可能有帮助';

  @override
  String get playerNightMode => '夜间音效';

  @override
  String get playerNightModeLine => '放大轻声对白，压低响亮场景的音量';

  @override
  String get playerNightModeNotHls => '放大轻声对白，压低响亮场景的音量，但对 HLS 视频无效';

  @override
  String get playerPassthrough => '音频直通';

  @override
  String get playerPassthroughAutoLine => '电视或功放支持时，直接输出原始音频，例如杜比';

  @override
  String get playerPassthroughOffLine => '由此设备解码声音。没有声音时可以试试';

  @override
  String get playerPassthroughNightMode => '夜间音效开启时不使用';

  @override
  String get playerPassthroughAppSound => '由应用解码声音时不使用';

  @override
  String get playerAdvanced => '高级';

  @override
  String get playerToneMapping => '色调映射';

  @override
  String get playerToneMappingNote =>
      'HDR 视频在非 HDR 屏幕上的显示方式。如果影片过暗或发白，可以换一种试试。';

  @override
  String get playerDeinterlace => '去隔行';

  @override
  String get playerDeinterlaceNote => '消除电视录像在画面运动时出现的细横线。';

  @override
  String get playerBackgroundAudio => '后台继续播放';

  @override
  String get playerBackgroundAudioLine => '切换到其他应用或关闭屏幕后，仍能听到视频的声音';

  @override
  String get settingsCrashNotice => 'SkyStream 意外关闭。';

  @override
  String settingsCrashNoticeWay(String settings, String section, String page) {
    return '可在“$settings › $section › $page”中保存报告。';
  }

  @override
  String get settingsCrashNoticeShare => '分享报告';

  @override
  String get settingsCrashNoticeSave => '保存报告…';

  @override
  String get settingsResetAlso =>
      '下载内容会保留，进度同步服务和 Debrid 的登录信息也会保留。字幕账户和你自己的 API 密钥会从应用中移除。';

  @override
  String get settingsResetConfirm => '重置';

  @override
  String get settingsResetClearing => '正在清除…';

  @override
  String get settingsResetDone => '设置、收藏和历史已清除。';

  @override
  String get settingsResetRefused => '无法重置，未做任何更改。';

  @override
  String get settingsResetNeedsRoom => '可能需要一些可用空间。';

  @override
  String get settingsResetPartly => '部分内容未能清除。';

  @override
  String get settingsResetAgain => '请重启 SkyStream 后重试。可能需要一些可用空间。';

  @override
  String get settingsFactoryStays =>
      '已完成的下载会留在此设备上，但不再列在 SkyStream 中。重置完成后 SkyStream 会关闭，再次打开即可重新开始。';

  @override
  String get settingsFactorySure => '我了解此操作无法撤销';

  @override
  String get settingsFactoryStopped => '重置已中止。未完成的下载可能已删除，其他内容保持不变。请释放一些空间后重试。';

  @override
  String get settingsFactoryDownloads => '无法删除未完成的下载。';

  @override
  String get settingsFactoryDownloadsOff => '重启 SkyStream 后，下载功能会恢复。';

  @override
  String get settingsFactorySignIns => '无法删除登录信息：系统的密码存储已锁定或无响应。';

  @override
  String get settingsFactoryRest => '删除其余内容';

  @override
  String get settingsFactoryRefused =>
      'Android 不允许 SkyStream 删除自己的数据。请在系统的应用信息页面删除：先选“存储”，再选“清除数据”。';

  @override
  String get settingsFactoryOpenSettings => '打开应用信息';

  @override
  String get settingsFactoryDone => '已完成。再次打开 SkyStream 即可重新开始。';

  @override
  String get settingsFactoryUnfinished =>
      'SkyStream 暂时未能删除全部内容，可能有其他应用仍在使用某个文件。';

  @override
  String get settingsResetOnly => '重置设置';

  @override
  String get settingsResetOnlyLine => '设置将恢复默认，随设置保存的登录信息也会移除。其他内容都会保留。';

  @override
  String get settingsSearch => '搜索设置';

  @override
  String get settingsLogs => '日志';

  @override
  String get settingsLogsNote =>
      '应用最近的活动，最新的在最前。报告中也有这些内容，还包括最近的崩溃记录和设备型号。其中可能出现片名、网站和文件夹名称；密码和密钥已去除。';

  @override
  String get settingsLogsEmpty => '暂无日志。';

  @override
  String get settingsReportSaveAs => '保存…';

  @override
  String get settingsReportSave => '保存报告';

  @override
  String get settingsReportSaveLine => '以文本文件保存到 Download/Skystream';

  @override
  String settingsReportSaved(String file) {
    return '已保存为 $file';
  }

  @override
  String get settingsReportFailed => '无法写入报告。';

  @override
  String get settingsReportNotAllowed => 'SkyStream 无权在此写入文件。请在设备的设置中允许。';

  @override
  String settingsLicenceCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个许可证',
    );
    return '$_temp0';
  }

  @override
  String get settingsPoweredByFlutter => '基于 Flutter 构建';

  @override
  String get settingsLicencesUnread => '无法读取许可证。';

  @override
  String get settingsStorage => '存储与重置';

  @override
  String get settingsCacheNotCleared => '部分临时缓存未能清除。';

  @override
  String updateYouHave(String version) {
    return '当前版本：$version';
  }

  @override
  String get updateWhatsNew => '更新内容';

  @override
  String get updateHide => '隐藏';

  @override
  String get updateHideLine => '按返回键可隐藏，下载会继续。';

  @override
  String updateReady(String version) {
    return 'SkyStream $version 已可安装。';
  }

  @override
  String updateReadyWay(String settings, String about) {
    return '请在“$settings › $about”中安装。';
  }

  @override
  String get updateNotAllowed => 'SkyStream 还没有安装应用的权限。请允许后重试。';

  @override
  String get updateNotOpened => '未能打开安装程序，请重试。';

  @override
  String get updateGone => '下载的文件已不存在，请重新下载。';

  @override
  String get updateStopped => '下载已中断，请重试。';

  @override
  String get updateNoNetwork => '无法下载更新：无网络连接。';

  @override
  String get updateDamaged => '下载的文件已损坏，请重试。';

  @override
  String updateNoRoom(String size) {
    return '空间不足：更新需要 $size。';
  }

  @override
  String get updateNoFile => '此版本没有适用于你设备的文件。';

  @override
  String get updateOpenPage => '打开发布页面';

  @override
  String updateUpToDate(String when) {
    return '已是最新 · 检查时间：$when';
  }

  @override
  String updateIsAvailable(String version) {
    return 'SkyStream $version 可供更新';
  }

  @override
  String updateComing(String percent) {
    return '正在下载 · $percent';
  }

  @override
  String get updateReadyLine => '已可安装';

  @override
  String get updateChecking => '正在检查…';

  @override
  String get updateNeverChecked => '尚未检查';

  @override
  String get updateCheckNoNetwork => '无法检查：无网络连接';

  @override
  String get updateCheckNoAnswer => '无法检查：GitHub 无响应';

  @override
  String get updateCheckTooMany => '无法检查：请求过多。请稍后重试。';

  @override
  String get updateCheckUnread => '无法检查：无法读取 GitHub 的响应';

  @override
  String get providersAllOff => '你的供应商均已停用';

  @override
  String get providersAllOffBody => '请在“扩展”中启用。';

  @override
  String get playerKeepRunningChannel => '在其他播放器中播放种子';

  @override
  String get playerKeepRunningTitle => 'SkyStream 正在后台运行';

  @override
  String get playerKeepRunningText => '另一个播放器正从这里获取视频。按“停止”后，那边也会停止播放。';

  @override
  String get playerKeepRunningStop => '停止';

  @override
  String extFaultOtherSystem(String what, String system, String page) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': '这是 $system 附加组件，请在“$page”中添加。',
      'other': '这是 $system 存储库，请在“$page”中添加。',
    });
    return '$_temp0';
  }

  @override
  String get extHubChecking => '正在检查…';

  @override
  String extHubCheckingOf(int done, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: '正在检查第 $done 个存储库，共 $total 个…',
      one: '正在检查 $total 个存储库…',
    );
    return '$_temp0';
  }

  @override
  String extHubUpdating(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '正在更新 $count 个供应商…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOffline => '离线 · 已安装的供应商仍可使用';

  @override
  String extHubAttention(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个需要处理',
    );
    return '$_temp0';
  }

  @override
  String extHubNotCheckedOne(String name) {
    return '无法检查 $name';
  }

  @override
  String extHubNotCheckedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '无法检查 $count 个存储库',
    );
    return '$_temp0';
  }

  @override
  String extHubUpdated(int count) {
    return '已更新 $count 个';
  }

  @override
  String get extHubUpToDate => '已是最新';

  @override
  String get extHubAutomatic => '供应商会自动更新';

  @override
  String get extNotChecked => '尚未检查';

  @override
  String extChecked(String when) {
    return '$when检查';
  }

  @override
  String get extAgoNow => '刚刚';

  @override
  String extAgoMinutes(int count) {
    return '$count 分钟前';
  }

  @override
  String extAgoHours(int count) {
    return '$count 小时前';
  }

  @override
  String extAgoDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 天前',
    );
    return '$_temp0';
  }

  @override
  String get extRowInstalling => '正在安装…';

  @override
  String extRowUpdatingTo(String version) {
    return '正在更新至 $version…';
  }

  @override
  String get extRowUpdating => '正在更新…';

  @override
  String get extRowRemoving => '正在移除…';

  @override
  String get extRowLoading => '正在加载…';

  @override
  String get extRowInstallFailed => '安装失败';

  @override
  String extRowUpdateFailedTo(String version) {
    return '更新至 $version 失败';
  }

  @override
  String get extRowUpdateFailed => '更新失败';

  @override
  String get extRowRemoveFailed => '移除失败';

  @override
  String extRowUpdatedTo(String version) {
    return '已更新至 $version';
  }

  @override
  String get extRowUpdated => '已更新';

  @override
  String get extRowRemoved => '已移除';

  @override
  String extRowNewer(String version) {
    return '有新版本 $version';
  }

  @override
  String extCheckRunning(String host) {
    return '正在处理 $host 的人机验证…';
  }

  @override
  String extCheckUnreachable(String host) {
    return '无法连接 $host';
  }

  @override
  String extCheckBlocked(String host) {
    return '$host 拦截了此应用';
  }

  @override
  String extCheckElsewhere(String host) {
    return '$host 跳转到了其他网站';
  }

  @override
  String extCheckNotCleared(String host) {
    return '$host 仍需人机验证';
  }

  @override
  String get extCheckOutdated => '需要较新版本的 Android System WebView';

  @override
  String extCheckRefused(String host) {
    return '$host 仍拒绝此应用';
  }

  @override
  String extCheckKeepsAsking(String host) {
    return '$host 反复要求验证';
  }

  @override
  String get extInstallCopy => '改用此版本';

  @override
  String extInstallNamed(String name) {
    return '安装 $name';
  }

  @override
  String extInstallCopyNamed(String name) {
    return '改用此版本的 $name';
  }

  @override
  String get extNotInAnyRepository => '不在任何存储库中';

  @override
  String get extBadgeDown => '故障';

  @override
  String get extBadgeSlow => '缓慢';

  @override
  String get extBadgeBeta => '测试版';

  @override
  String get extBadgeNew => '新';

  @override
  String extCountProviders(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString 个供应商',
    );
    return '$_temp0';
  }

  @override
  String extCountInstalled(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '已安装 $countString 个';
  }

  @override
  String extCountNew(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '新增 $countString 个';
  }

  @override
  String get extRepoEmpty => '没有内容';

  @override
  String get extRepoFailed => '无法加载';

  @override
  String extRepoFrom(String name) {
    return '来自 $name';
  }

  @override
  String extCollectionFollows(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已关注 $countString 个存储库',
    );
    return '$_temp0';
  }

  @override
  String get extSectionListed => '存储库中';

  @override
  String extSearchHint(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '搜索 $countString 个供应商',
      zero: '搜索供应商',
    );
    return '$_temp0';
  }

  @override
  String extNoMatch(String query) {
    return '没有匹配“$query”的供应商';
  }

  @override
  String get extNothingInstalled => '尚未安装任何内容。打开下方的存储库来安装供应商。';

  @override
  String get extFirstRunTitle => '添加存储库以获取供应商';

  @override
  String get extFirstRunBody => '存储库会列出可安装的供应商。请粘贴地址或输入短代码。';

  @override
  String get extAddRepository => '添加存储库';

  @override
  String get refreshRepository => '刷新';

  @override
  String extensionSystemOff(String system) {
    return '$system 已停用';
  }

  @override
  String extFormSubtitle(String version) {
    return '设置 · 版本 $version';
  }

  @override
  String get extFormProviders => '供应商';

  @override
  String get extFormNoneOn => '其中的供应商均未启用';

  @override
  String get extFormAddress => '网站地址';

  @override
  String get extFormAddressOwn => '扩展自带的地址';

  @override
  String get extFormAddressOther => '其他地址…';

  @override
  String get extFormNothing => '没有可设置的内容。';

  @override
  String get extFormSwitchOn => '启用后才能看到全部设置。';

  @override
  String get extFormNotRunning => '扩展目前未运行';

  @override
  String get extFormReading => '正在读取设置…';

  @override
  String extFormMissing(String reason) {
    return '部分设置可能缺失：$reason';
  }

  @override
  String get extFormDiscardTitle => '放弃更改？';

  @override
  String get extFormDiscard => '放弃';

  @override
  String get extFormKeepEditing => '继续编辑';

  @override
  String get extFormNotSaved => '无法保存。你的更改仍在这里，请重试。';

  @override
  String get extFormNoRoom => '无法保存：此设备空间不足。你的更改仍在这里，请释放一些空间后再次保存。';

  @override
  String get extFormSaved => '设置已保存';

  @override
  String extFormProvidersOff(int off, int all) {
    String _temp0 = intl.Intl.pluralLogic(
      off,
      locale: localeName,
      other: '$all 个供应商中有 $off 个已停用',
    );
    return '$_temp0';
  }

  @override
  String extSwapUnknown(String version, String repoName) {
    return '将安装 $repoName 提供的版本 $version，替换现有的扩展，此后只从 $repoName 获取更新。';
  }

  @override
  String extSwapKeeps(String repoName) {
    return '你在现有扩展中的设置（包括密码）会单独保留，换回来时即可恢复。新装的扩展从头开始，不含这些设置。仅在信任 $repoName 时安装。';
  }

  @override
  String playerGoOnFrom(String time) {
    return '从 $time 继续';
  }

  @override
  String playerGoOnFromOtherDevice(String time) {
    return '从 $time 继续，即你在另一台设备上停止的位置';
  }

  @override
  String extInstallFrom(String name) {
    return '从 $name 安装';
  }

  @override
  String get extDetailUpdatesFrom => '更新自';

  @override
  String get extDetailAlsoIn => '也见于';

  @override
  String extDetailVersionNewer(String version, String newer) {
    return '$version（有新版本 $newer）';
  }

  @override
  String get extDetailAuthors => '作者';

  @override
  String get extDetailLanguages => '语言';

  @override
  String get extDetailTypes => '内容类型';

  @override
  String get extDetailSize => '大小';

  @override
  String get extDetailPackage => '包名';

  @override
  String get extDetailUnlisted => '仍可使用，但不再获得更新';

  @override
  String extDetailUndo(String name) {
    return '从 $name 重新安装即可撤销';
  }

  @override
  String extRemoveBody(String name) {
    return '来自 $name 的收藏会保留。你在此扩展中的设置（包括密码）会留在此设备上，直到你删除这些设置。';
  }

  @override
  String get extForget => '删除设置';

  @override
  String extForgetTitle(String name) {
    return '删除 $name 的设置？';
  }

  @override
  String get extForgetBody => '此扩展保存在此设备上的所有内容都会删除，包括密码。重新安装后将从头开始。';

  @override
  String extForgotten(String name) {
    return '已删除 $name 的设置';
  }

  @override
  String extToastInstalled(String name) {
    return '已安装 $name';
  }

  @override
  String extToastUpdated(String name) {
    return '已更新 $name';
  }

  @override
  String extToastInstallFailed(String name) {
    return '无法安装 $name';
  }

  @override
  String extToastUpdateFailed(String name) {
    return '无法更新 $name';
  }

  @override
  String extToastRemoveFailed(String name) {
    return '无法移除 $name';
  }

  @override
  String extRemoveRepoGoes(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '将移除此存储库以及从中安装的 $countString 个供应商。',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveRepoOnly => '将移除此存储库。';

  @override
  String get extRemoveRepoNothing => '没有从中安装任何内容。';

  @override
  String extRemoveRepoMoves(int count, String name) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString 个供应商会保留，并改从 $name 获取更新。',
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
      other: '$countString 个供应商会保留，但不再获得更新。',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveRepoSettings => '相关设置（包括密码）会留在此设备上。';

  @override
  String extRemoveRepoUnfollows(String name) {
    return '将取消关注 $name。';
  }

  @override
  String get extRemoveRepoChanged => '在此期间情况有变。';

  @override
  String extSwapRemoved(String version, String repoName) {
    return '将安装 $repoName 提供的版本 $version，此后只从 $repoName 获取更新。';
  }

  @override
  String extSwapLeft(String repoName) {
    return '之前移除的扩展留在此设备上的内容（包括密码）不会共享，新装的扩展无法读取。仅在信任 $repoName 时安装。';
  }

  @override
  String get debrid => 'Debrid';

  @override
  String get debridAbout => '通过你的 Debrid 服务，以直链播放种子。';

  @override
  String get debridNotPremium => '非付费账户';

  @override
  String debridCodeRefused(String service) {
    return '$service 已不再接受此密钥';
  }

  @override
  String get debridCodeUnread => '目前无法读取已保存的密钥';

  @override
  String get debridStoreUnread => '目前无法读取安全存储';

  @override
  String get debridService => '服务';

  @override
  String get debridCode => '密钥';

  @override
  String get debridShowCode => '显示密钥';

  @override
  String debridCodeFrom(String page) {
    return '从 $page 复制。';
  }

  @override
  String debridCodeNeeded(String service) {
    return '请输入 $service 密钥。';
  }

  @override
  String debridCodeNeededUnread(String service) {
    return '请输入 $service 密钥。目前无法读取已保存的密钥。';
  }

  @override
  String get debridCodeSaved => '密钥已保存。';

  @override
  String get debridReplace => '更换';

  @override
  String debridCodeWrong(String service) {
    return '$service 提示此密钥有误。请从账户页面重新复制。';
  }

  @override
  String debridNoAnswer(String service) {
    return '$service 未及时响应。';
  }

  @override
  String get debridOffline => '你似乎处于离线状态。';

  @override
  String debridTrouble(String service) {
    return '$service 目前出现问题。';
  }

  @override
  String debridTooMany(String service) {
    return '$service 收到的请求过多。请等待一分钟。';
  }

  @override
  String debridBlocked(String service) {
    return '$service 拒绝了此网络，可能是因为 VPN 或你的网络运营商。';
  }

  @override
  String debridLocked(String service) {
    return '$service 已锁定此账户。';
  }

  @override
  String debridSays(String service, String message) {
    return '$service 提示：$message';
  }

  @override
  String debridAnswerUnread(String service) {
    return 'SkyStream 无法读取 $service 的响应。请稍后重试。';
  }

  @override
  String get debridNotSaved => '无法保存密钥。磁盘是否已满？';

  @override
  String get debridNotDeleted => '无法删除密钥。磁盘是否已满？';

  @override
  String get debridCodeUnreadNote => '目前无法读取已保存的密钥。在能够读取之前，Debrid 会停用。';

  @override
  String get debridStoreUnreadNote => '目前无法读取安全存储。如果其中保存了密钥，在能够读取之前无法使用。';

  @override
  String get debridDisconnectBody => '已保存的密钥会删除。再次连接时需要重新输入。';

  @override
  String get libraryReasonDebridSignIn => '请登录 Debrid 服务';

  @override
  String get libraryReasonDebridAccount => 'Debrid 账户目前无法接收更多内容';

  @override
  String get libraryReasonDebridFetch => '你的 Debrid 服务无法获取此文件';

  @override
  String get libraryDebridFetches => '你的 Debrid 服务正在获取此文件';

  @override
  String get libraryNoticeOpen => '打开 SkyStream 可继续。';

  @override
  String libraryNoticeCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString 个下载',
    );
    return '$_temp0';
  }

  @override
  String libraryNoticeFinishedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个下载已完成',
    );
    return '$_temp0';
  }

  @override
  String libraryNoticeStoppedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个下载已停止',
    );
    return '$_temp0';
  }

  @override
  String get libraryNoticeNoMemory => '正在等待此设备有更多可用内存';

  @override
  String extInstallAll(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '全部安装（$countString）';
  }

  @override
  String get extAllInstalled => '已全部安装';

  @override
  String get extStop => '停止';

  @override
  String extInstallingOf(int at, int total) {
    final intl.NumberFormat atNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String atString = atNumberFormat.format(at);
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return '正在安装 $atString/$totalString…';
  }

  @override
  String extCountFailed(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString 个失败';
  }

  @override
  String get extInstallStopped => '已停止';

  @override
  String extCountElsewhere(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString 个来自其他存储库',
    );
    return '$_temp0';
  }

  @override
  String extInstalledFrom(String name) {
    return '安装自 $name';
  }

  @override
  String get extStopFollowing => '取消关注';

  @override
  String extStopFollowingAsk(String name) {
    return '取消关注 $name？';
  }

  @override
  String get extStopFollowingBody => '由此添加的存储库及其扩展会保留。以后新列出的存储库不再自动添加。';

  @override
  String get extCollectionBrought => '由此添加的存储库';

  @override
  String extCollectionMissing(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '另外列出的 $count 个不在这里。',
    );
    return '$_temp0';
  }

  @override
  String get extCollectionBroughtNone => '列出的存储库都不在这里。';

  @override
  String get extAddHelp => '粘贴地址，或输入短代码。';

  @override
  String get extAddField => '存储库地址或短代码';

  @override
  String get extAddPaste => '粘贴';

  @override
  String get extAddNothingToPaste => '没有可粘贴的文本';

  @override
  String get extAddAdd => '添加';

  @override
  String get extAddAdding => '正在添加…';

  @override
  String extAddReading(int done, int total) {
    return '$done/$total 个存储库…';
  }

  @override
  String extAddOpenPage(String page) {
    return '打开“$page”';
  }

  @override
  String extAddAdded(String name, String what) {
    return '已添加 $name · $what';
  }

  @override
  String extAddAddedNamed(String name) {
    return '已添加 $name';
  }

  @override
  String extAddFollowed(int count, String name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已从 $name 添加 $count 个存储库',
    );
    return '$_temp0';
  }

  @override
  String extAddFollowedSome(int count, int total, String name) {
    return '已从 $name 添加 $count 个存储库，共 $total 个';
  }

  @override
  String extAddAlready(String name) {
    return '已经添加过了 · $name';
  }

  @override
  String get extSettingsNeedsAttention => '设置，需要处理';

  @override
  String extNewsUpdatedOne(String name) {
    return '已更新 $name';
  }

  @override
  String extNewsUpdatedTwo(String first, String second) {
    return '已更新 $first 和 $second';
  }

  @override
  String extNewsUpdated(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已更新 $count 个供应商',
    );
    return '$_temp0';
  }

  @override
  String extNewsFreshOne(String name) {
    return '新供应商：$name';
  }

  @override
  String extNewsFreshTwo(String first, String second) {
    return '新供应商：$first 和 $second';
  }

  @override
  String extNewsFresh(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个新供应商',
    );
    return '$_temp0';
  }

  @override
  String extNewsUpdatedExtensions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已更新 $count 个扩展',
    );
    return '$_temp0';
  }

  @override
  String extNewsFreshOneExtension(String name) {
    return '新扩展：$name';
  }

  @override
  String extNewsFreshTwoExtensions(String first, String second) {
    return '新扩展：$first 和 $second';
  }

  @override
  String extNewsFreshExtensions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个新扩展',
    );
    return '$_temp0';
  }

  @override
  String extSwapMayKeep(String repoName) {
    return '不清楚你在现有扩展中的设置属于哪个存储库，因此新装的扩展可能会读取这些设置，包括密码。仅在信任 $repoName 时安装。';
  }

  @override
  String extSwapGets(String repoName) {
    return '你在现有扩展中的设置（包括密码）原本就属于 $repoName 提供的扩展，因此新装的扩展会得到这些设置。仅在信任 $repoName 时安装。';
  }

  @override
  String extSwapKeepsFor(String source, String repoName) {
    return '你在现有扩展中的设置（包括密码）会为 $source 提供的扩展保留，新装的扩展无法读取。仅在信任 $repoName 时安装。';
  }

  @override
  String extSwapGoesBack(String repoName) {
    return '你在现有扩展中的设置（包括密码）会单独保留。新装的扩展会恢复你以前从 $repoName 安装时所做的设置。仅在信任 $repoName 时安装。';
  }

  @override
  String extKeptFrom(String source) {
    return '从 $source 安装时的设置仍保留着，但现有的扩展无法读取。';
  }

  @override
  String get extKeptOld => '以前的设置仍保留着，但不清楚属于哪个存储库。现有的扩展无法读取。';

  @override
  String get extKeptUse => '在此使用';

  @override
  String extKeptUseFrom(String source) {
    return '使用来自 $source 的设置';
  }

  @override
  String get extKeptUseOld => '使用以前的设置';

  @override
  String extKeptTitle(String name) {
    return '在此使用 $name 的这些设置？';
  }

  @override
  String extKeptBody(String name, String source, String repoName) {
    return '使用后，现有的 $name 将可以读取你从 $source 安装时所做的设置，包括密码；你在现有的 $name 中所做的设置会删除。仅在信任 $repoName 时继续。';
  }

  @override
  String extKeptBodyOld(String name, String repoName) {
    return '不清楚这些设置属于哪个存储库。使用后，现有的 $name 将可以读取这些设置，包括密码；你在现有的 $name 中所做的设置会删除。仅在信任 $repoName 时继续。';
  }

  @override
  String extKeptUsed(String name) {
    return '$name 已在使用这些设置';
  }

  @override
  String get titleChannelDetails => '频道详情';

  @override
  String playerQualityLowered(String quality, String better) {
    return '已切换到 $quality。$better 对这台设备要求过高。';
  }

  @override
  String get titleDownloadByDebrid => '将由你的 Debrid 服务获取';

  @override
  String get titleDownloadAllByDebrid => '这几集将由你的 Debrid 服务获取';

  @override
  String titleDebridRefused(String service) {
    return '$service 不接受此密钥';
  }

  @override
  String titleDebridRefusedWay(
    String settings,
    String accounts,
    String debrid,
  ) {
    return '请在“$settings › $accounts › $debrid”中重新输入。';
  }

  @override
  String extRowMoved(String name) {
    return '现在从 $name 获取更新';
  }

  @override
  String get extAboutProvider => '关于此供应商';

  @override
  String extHubPaused(String system) {
    return '$system 停用期间暂停更新';
  }

  @override
  String get extNuvioSwitch => 'Nuvio 刮削器';

  @override
  String get extNuvioOn => '与其他扩展一起为电影和剧集查找来源。';

  @override
  String get extNuvioOff => '已停用：不会向任何刮削器查询来源。不会移除任何内容。';

  @override
  String get extLeftForgetOne => '删除设置';

  @override
  String get extLeftForget => '删除设置';

  @override
  String extLeftBehind(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString 个供应商留有设置',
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
      other: '$countString 个留有设置',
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
      other: '删除 $countString 个供应商的设置？',
    );
    return '$_temp0';
  }

  @override
  String get extLeftBody => '密码也会删除。此操作无法撤销。';

  @override
  String extLeftForgotten(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已删除 $countString 个供应商的设置',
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
      other: '无法删除 $countString 个供应商的设置',
    );
    return '$_temp0';
  }

  @override
  String get extLeftNone => '没有可删除的设置';

  @override
  String extHubUpdatingExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '正在更新 $countString 个扩展…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineExtensions => '离线 · 已安装的扩展仍可使用';

  @override
  String get extHubAutomaticExtensions => '扩展会自动更新';

  @override
  String extCountExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString 个扩展',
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
      other: '搜索 $countString 个扩展',
      zero: '搜索扩展',
    );
    return '$_temp0';
  }

  @override
  String extNoMatchExtensions(String query) {
    return '没有匹配“$query”的扩展';
  }

  @override
  String get extNothingInstalledExtensions => '尚未安装任何内容。打开下方的存储库来安装扩展。';

  @override
  String get extFirstRunExtensionsTitle => '添加存储库以获取扩展';

  @override
  String get extFirstRunExtensionsBody => '存储库会列出可安装的扩展。请粘贴地址或输入短代码。';

  @override
  String extRemoveRepoGoesExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '将移除此存储库以及从中安装的 $countString 个扩展。',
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
      other: '$countString 个扩展会保留，但不再获得更新。',
    );
    return '$_temp0';
  }

  @override
  String get extAboutExtension => '关于此扩展';

  @override
  String get extAboutScraper => '关于此刮削器';

  @override
  String extRemoveBodyBookmarks(String name) {
    return '来自 $name 的收藏会保留。';
  }

  @override
  String get extAddHelpLink => '粘贴地址或 cloudstreamrepo:// 链接，或输入短代码。';

  @override
  String get extAddsRepositories => '用于添加存储库';

  @override
  String extNamesAndMore(String names, int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$names 和另外 $countString 个';
  }

  @override
  String extRowNewerPaused(String version, String system) {
    return '版本 $version 已就绪，启用 $system 后会安装。';
  }

  @override
  String extAddedBy(String name) {
    return '由 $name 添加';
  }

  @override
  String extOpenSite(String host) {
    return '打开 $host';
  }

  @override
  String extSupportCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '消息（$countString）';
  }

  @override
  String get extWindowOpening => '正在打开设置…';

  @override
  String get extWindowOpeningMessages => '正在打开消息…';

  @override
  String get extWindowNone => '已没有设置窗口';

  @override
  String get extWindowNoMessages => '已没有消息';

  @override
  String get extWindowNotOpened => '无法打开扩展窗口';

  @override
  String get extWindowApplying => '正在应用设置…';

  @override
  String get extWindowApplied => '设置已应用';

  @override
  String get extWindowNotApplied => '已保存，但目前无法加载';

  @override
  String get extWindowStopped => '扩展窗口已停止运行';

  @override
  String extWhy(String what, String why) {
    return '$what：$why';
  }

  @override
  String get libraryOnlyOneHere => '此设备内存较小，每次只使用一个';

  @override
  String get extFormPassword => '密码已保存';

  @override
  String get extFormPasswordShut => '密码已保存，但目前无法读取';

  @override
  String get extFormPasswordLost => '已保存的密码无法再读取';

  @override
  String get extFormPasswordReplace => '更换';

  @override
  String get extFormPasswordRemove => '移除';

  @override
  String get extFormPasswordGoes => '保存后将移除';

  @override
  String get extFormPasswordEmpty => '留空则保留已保存的密码。';

  @override
  String get extFormNoNumber => '这不是数字';

  @override
  String get extFormNotChosen => '未选择';

  @override
  String get extFormDefaults => '使用默认值';

  @override
  String get extFormShut => '目前无法读取已保存的密码，因为此设备的安全存储无响应。在能够读取之前，此刮削器不会运行。';

  @override
  String get extFormLost => '此设备已无法读取部分已保存的设置。重新输入并保存后，此刮削器才会运行。';

  @override
  String get extFormKeyShut =>
      '无法保存：此设备的安全存储无响应。你的更改仍在这里。请重试，或选择“仍要保存”：之后你需要重新输入为刮削器保存的所有其他密码。';

  @override
  String get extFormUnread => '目前无法读取已保存的设置。这些设置仍保留着。';

  @override
  String extFormNoFields(String reason) {
    return '$reason。已保存的设置仍保留着。';
  }

  @override
  String extCountScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString 个刮削器',
    );
    return '$_temp0';
  }

  @override
  String extCountOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '已启用 $countString 个';
  }

  @override
  String extCountGone(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '已移除 $countString 个';
  }

  @override
  String get extNotCheckedNow => '未检查';

  @override
  String extSearchHintScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '搜索 $countString 个刮削器',
      zero: '搜索刮削器',
    );
    return '$_temp0';
  }

  @override
  String extNoMatchScrapers(String query) {
    return '没有匹配“$query”的刮削器';
  }

  @override
  String get extNothingOn => '没有启用任何刮削器。打开下方的存储库来启用。';

  @override
  String get extFirstRunScrapersTitle => '添加存储库以获取刮削器';

  @override
  String get extFirstRunScrapersBody => '存储库会列出可启用的刮削器。请粘贴存储库的地址。';

  @override
  String extHubUpdatingScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '正在更新 $countString 个刮削器…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineScrapers => '离线 · 刮削器保持不变';

  @override
  String get extHubAutomaticScrapers => '刮削器会自动更新';

  @override
  String get extTest => '测试';

  @override
  String get extTesting => '正在测试…';

  @override
  String extTestSources(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString 个来源',
    );
    return '$_temp0';
  }

  @override
  String extTestHeight(String height) {
    return '最高 ${height}p';
  }

  @override
  String get extTestNone => '未找到测试作品的来源';

  @override
  String get extTestNoneWhy => '针对小型或地区性网站的刮削器，可能只是没有收录此作品';

  @override
  String get extTestFailed => '测试失败';

  @override
  String extTestFailedWhy(String reason) {
    return '测试失败：$reason';
  }

  @override
  String get extPasswordMissing => '密码缺失';

  @override
  String get extPasswordMissingWhy => '此设备无法读取已保存的密码。请在此刮削器的设置中重新输入。';

  @override
  String extLeftOut(String name) {
    return '无法与 $name 同时运行';
  }

  @override
  String get extLeftOutWhy => '两者只能启用一个。要使用此刮削器，需停用另一个';

  @override
  String get extBadgeOffByDefault => '默认停用';

  @override
  String get extBadgeLimited => '来源较少';

  @override
  String get extBadgeNotHere => '不支持此设备';

  @override
  String get extMarkOffByDefault => '作者默认将此刮削器停用，由你决定是否启用';

  @override
  String get extMarkLimited => '作者表示此刮削器找到的来源较少';

  @override
  String get extMarkNotHere => '此刮削器是为其他类型的设备制作的，因此无法在此启用';

  @override
  String get extDetailFormats => '格式';

  @override
  String get extTurnAllOn => '全部启用';

  @override
  String get extTurnAllOff => '全部停用';

  @override
  String extTurnedOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已启用 $countString 个刮削器',
      zero: '原本就已全部启用',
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
      other: '已停用 $countString 个刮削器',
      zero: '原本就已全部停用',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveScrapers =>
      '此存储库的刮削器连同设置和密码都会从此设备中移除。其他存储库的刮削器也在使用的设置会保留。';

  @override
  String extRemoveScrapersOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '此存储库有 $countString 个刮削器已启用。',
      zero: '此存储库的刮削器均未启用。',
    );
    return '$_temp0';
  }

  @override
  String get extAddHelpAddress => '粘贴 Nuvio 存储库的清单地址。';

  @override
  String get extAddFieldAddress => '存储库地址';

  @override
  String get libraryFolderLost => '将保存到 SkyStream 自己的文件夹。应用已无法使用以前的下载文件夹。';

  @override
  String migrationPartFailed(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': '无法转移设置。',
      'secrets': '无法转移登录信息。',
      'history': '无法转移观看历史。',
      'library': '无法转移收藏。',
      'downloads': '无法转移下载。',
      'extensionData': '无法转移扩展保存的数据。',
      'extensions': '无法转移扩展。',
      'other': '无法转移媒体库的一部分。',
    });
    return '$_temp0';
  }

  @override
  String get migrationPartHint => '请重试，或跳过此部分。这部分内容会留在此设备上。';

  @override
  String migrationStoppedAt(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': '更新在处理设置时停止。',
      'secrets': '更新在处理登录信息时停止。',
      'history': '更新在处理观看历史时停止。',
      'library': '更新在处理收藏时停止。',
      'downloads': '更新在处理下载时停止。',
      'extensionData': '更新在处理扩展保存的数据时停止。',
      'extensions': '更新在处理扩展时停止。',
      'other': '更新在处理媒体库的一部分时停止。',
    });
    return '$_temp0请重试，或跳过此部分。这部分内容会留在此设备上。';
  }

  @override
  String get migrationStoppedAgain => '请重试，或跳过其余部分。其余内容会留在此设备上。';

  @override
  String get migrationNoRoom => '此设备已没有剩余空间。';

  @override
  String get migrationNoRoomHint => '请释放一些空间后重试。也可以现在就打开 SkyStream，下次启动时会再次尝试。';

  @override
  String get migrationNoRoomOnly => '请释放一些空间后重试。';

  @override
  String get migrationNotRead => '媒体库更新未完成。';

  @override
  String get migrationNotReadHint => '请重试。也可以现在就打开 SkyStream，下次启动时会再次尝试。';

  @override
  String get migrationTryAgain => '重试';

  @override
  String get migrationContinue => '跳过此部分';

  @override
  String get migrationContinueRest => '跳过其余部分';

  @override
  String get migrationNotNow => '以后再说';

  @override
  String get importNewsTitle => '旧版本的部分内容未能转移';

  @override
  String importNewsPart(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': '设置',
      'secrets': '登录信息',
      'history': '观看历史',
      'library': '收藏',
      'downloads': '下载',
      'extensionData': '扩展保存的数据',
      'extensions': '扩展',
      'other': '媒体库的一部分',
    });
    return '$_temp0';
  }

  @override
  String importNewsStays(String settings, String app) {
    return '旧版本的数据仍在此设备上。请现在重试，或稍后在“$settings › $app”中重试。';
  }

  @override
  String importNewsExtensions(int count, String settings) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '有 $count 个扩展需要重新安装',
    );
    return '$_temp0，请前往“$settings”。';
  }

  @override
  String importNewsSignIns(String settings, String accounts) {
    return '如果你登录过进度同步服务，请在“$settings › $accounts”中重新登录。';
  }

  @override
  String get homeNoPageBody => '你的扩展没有首页内容。请在“探索”或“搜索”中查找作品。';

  @override
  String get extAddonsTitle => '你的附加组件';

  @override
  String get extAddonsOrder => '按此顺序查询。作品详情取自第一个能提供的附加组件。';

  @override
  String get extAddonsNone => '暂无附加组件。请通过地址添加，或从下方选择。';

  @override
  String get extAddonLink => '附加组件链接';

  @override
  String get extAddonHelp =>
      '粘贴附加组件的地址或 stremio:// 链接。在其网站上设置好之后，请复制“Install”按钮的链接。';

  @override
  String get extAddonCatalogs => '目录';

  @override
  String extAddonAnswered(String when) {
    return '$when有响应';
  }

  @override
  String extAddonNoAnswer(String when, String reason) {
    return '$when无响应：$reason';
  }

  @override
  String get extAddonNeedsSetup => '未设置';

  @override
  String get extAddonOffHelps => '已停用，但仍为其他附加组件提供详情和搜索。';

  @override
  String get extAddonSetUp => '去网站设置';

  @override
  String extAddonSetUpNamed(String name) {
    return '去网站设置 $name';
  }

  @override
  String extAddonSetUpElsewhere(String host) {
    return '请在手机或电脑上打开 $host 进行设置，然后添加网站给出的链接。';
  }

  @override
  String get extAddonConfigure => '在浏览器中配置';

  @override
  String get extAddonAgain => '重新添加';

  @override
  String extAddonAgainNamed(String name) {
    return '重新添加 $name';
  }

  @override
  String extAddonPriority(int place, int count) {
    return '优先级：第 $place 位，共 $count 位';
  }

  @override
  String get extAddonMoveUp => '上移';

  @override
  String get extAddonMoveDown => '下移';

  @override
  String get extAddonCheck => '检查此附加组件';

  @override
  String get extAddonHelps => '协助其他附加组件';

  @override
  String get extAddonHelpsLine => '其他附加组件没有详情或搜索时，由此附加组件补充。停用后，部分作品将无法打开。';

  @override
  String get extAddonRemoveBody =>
      '此附加组件的目录和来源会移除。你从中收藏的作品会保留；如果其他附加组件也有，仍可打开。';

  @override
  String get extAddonRemoveHelps => '此附加组件仍会为其他附加组件提供详情和搜索。';

  @override
  String extAddonReplaced(String name) {
    return '已更新 $name。新配置替换了旧配置。';
  }

  @override
  String get extAddonServer => '服务器';

  @override
  String get extAddonGives => '提供内容';

  @override
  String get extAddonAbout => '关于此附加组件';

  @override
  String extAddonSearchHint(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '搜索 $count 个附加组件',
      zero: '搜索附加组件',
    );
    return '$_temp0';
  }

  @override
  String extAddonNoMatch(String query) {
    return '没有匹配“$query”的附加组件';
  }

  @override
  String get extAboutCinemeta => 'Stremio 自己的电影和剧集目录，附详细信息';

  @override
  String get extAboutOpenSubtitles => '多种语言的字幕';

  @override
  String get extDiscoverTitle => '发现';

  @override
  String extDiscoverFailed(String reason) {
    return '“发现”无法加载：$reason';
  }

  @override
  String get extDiscoverEmpty => 'Stremio 的列表目前是空的。';

  @override
  String get extDiscoverOffline => '当前处于离线状态。请联网后重试。';

  @override
  String get extDiscoverUnread => '无法读取 Stremio 的列表。请稍后重试。';

  @override
  String extHubCheckingAddons(int done, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: '正在检查第 $done 个附加组件，共 $total 个…',
      one: '正在检查 $total 个附加组件…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineAddons => '离线 · 附加组件需要网络连接';

  @override
  String extHubNotCheckedAddons(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '无法检查 $count 个附加组件',
    );
    return '$_temp0';
  }

  @override
  String get extHubAutomaticAddons => '附加组件会自动更新';

  @override
  String get extUpdateWebView => '更新 WebView';

  @override
  String get libraryAllDownloads => '所有下载内容';

  @override
  String extHomeShows(String name) {
    return '首页现在显示 $name';
  }

  @override
  String get extAddonOnExplore => '此附加组件的目录在“探索”中';

  @override
  String get extensionPageAsks => '网页';

  @override
  String get extListInstalled => '所有已安装内容';

  @override
  String get extReposInUse => '使用中';

  @override
  String get extReposMore => '其他存储库';

  @override
  String extSearchRepositories(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '搜索 $countString 个存储库',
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

    return '已安装 $countString/$totalString';
  }

  @override
  String extOnOfTotal(int count, int total) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return '已启用 $countString/$totalString';
  }

  @override
  String playerSubtitleKeyRefused(
    String service,
    String settings,
    String accounts,
  ) {
    return '$service 不接受此密钥。请在“$settings › $accounts”中重新输入。';
  }

  @override
  String playerSubtitleSignInRefused(
    String service,
    String settings,
    String accounts,
  ) {
    return '$service 不接受此用户名或密码。请在“$settings › $accounts”中重新输入。';
  }

  @override
  String get extReposFollowed => '已关注的列表';

  @override
  String playerQualityLoweredSlow(String quality, String better) {
    return '已切换到 $quality。当前连接速度太慢，无法流畅播放 $better。';
  }

  @override
  String playerSourceChangedSlow(String source, String before) {
    return '已切换到 $source。$before 加载太慢。';
  }

  @override
  String playerTooSlowOffer(String options, String tab) {
    return '此来源加载太慢。其他选择：$options › $tab';
  }

  @override
  String playOnDevice(String name) {
    return '在 $name 上播放';
  }

  @override
  String playOnSent(String name) {
    return '已发送到 $name';
  }

  @override
  String playOnNotReached(String name) {
    return '$name 没有响应。请在该设备上打开 SkyStream；两台设备需连接同一 Wi-Fi。';
  }

  @override
  String playOnRefused(String name) {
    return '$name 无法打开此作品。';
  }

  @override
  String get phoneRemote => '手机遥控器';

  @override
  String get phoneRemoteLineHere => '用手机控制此设备上的 SkyStream';

  @override
  String get phoneRemoteLinePhone => '控制电视或电脑上的 SkyStream';

  @override
  String get remoteAllow => '允许手机控制 SkyStream';

  @override
  String get remoteAllowLine => '通过家庭网络连接，无需互联网';

  @override
  String get remoteStepNetwork => '将手机连接到同一家庭网络。';

  @override
  String remoteStepOpen(String settings, String page) {
    return '在手机上打开 SkyStream，然后进入“$settings › $page”。';
  }

  @override
  String remoteStepChoose(String name) {
    return '在该页面选择 $name，并输入此代码：';
  }

  @override
  String get remoteScan => '或用手机相机扫描此二维码。';

  @override
  String get remoteQrCode => '用于连接手机的二维码';

  @override
  String remoteAddressHere(String address) {
    return '手机找不到此设备？请在手机上输入此地址：$address';
  }

  @override
  String get remoteCodeSpent => '输入错误代码的次数过多。';

  @override
  String get remotePhones => '手机';

  @override
  String get remotePhoneUnnamed => '一部手机';

  @override
  String get remoteForgetPhone => '重新连接之前，该手机无法控制此设备上的 SkyStream。';

  @override
  String get remoteForgetDevice => '重新连接之前，这部手机无法控制该设备。';

  @override
  String get remoteNotSeen => '手机无法自动找到此设备。请在手机上输入此设备的地址。';

  @override
  String get remoteNotAllowed =>
      'SkyStream 没有在你的网络中查找设备的权限。请前往此设备的设置，在“本地网络”中允许 SkyStream。';

  @override
  String get remoteNotOpened => '无法开启手机遥控器。';

  @override
  String get remoteNoNetwork => '此设备未连接到家庭网络。';

  @override
  String get remoteWindows =>
      '手机都连不上？请在 Windows 中将此网络设为“专用”。如果仍然不行，需要由管理员在防火墙中允许 SkyStream。';

  @override
  String get remoteYourDevices => '你的设备';

  @override
  String get remoteNearby => '此网络中的设备';

  @override
  String get remoteLooking => '正在查找电视和电脑…';

  @override
  String remoteHowTo(String settings, String page) {
    return '在电视或电脑上打开 SkyStream，进入“$settings › $page”并开启该功能。两台设备需连接同一 Wi-Fi。酒店等场所的网络会隔离各台设备，因此无法使用。';
  }

  @override
  String get remoteTypeAddress => '输入地址';

  @override
  String get remoteTypeAddressLine => '地址显示在电视或电脑上的代码下方';

  @override
  String get remoteAddress => '地址';

  @override
  String get remoteAddressWrong => '这不是家庭网络中的地址';

  @override
  String get remoteNobodyThere => '此地址没有 SkyStream 响应';

  @override
  String remoteCodeHelp(String name) {
    return '请输入 $name 上显示的 6 位数字。';
  }

  @override
  String get remoteConnect => '连接';

  @override
  String remoteInvite(String name) {
    return '将这部手机连接到 $name？';
  }

  @override
  String get remoteInviteBody => '连接后，这部手机可以控制该设备上的 SkyStream。';

  @override
  String remoteInviteKnown(String name) {
    return '$name 已连接。除非你刚刚扫描了其屏幕上的二维码，否则不要重新连接。';
  }

  @override
  String get remoteWrongCode => '代码错误。请查看屏幕，然后重新输入。';

  @override
  String remoteShowsNone(String name, String settings, String page) {
    return '$name 现在没有显示代码。请在该设备上打开“$settings › $page”。';
  }

  @override
  String remoteBusy(String name) {
    return '$name 正在与另一部手机连接。请稍后再试。';
  }

  @override
  String remoteForgotten(String name) {
    return '$name 不再识别这部手机。请重新连接。';
  }

  @override
  String remoteVersions(String name) {
    return '请更新这部手机和 $name 上的 SkyStream。';
  }

  @override
  String remoteConnecting(String name) {
    return '正在连接 $name…';
  }

  @override
  String remotePlayingOn(String name) {
    return '正在 $name 上播放';
  }

  @override
  String remoteTitleLooking(String title) {
    return '正在查找 $title…';
  }

  @override
  String remoteTitleMissing(String title) {
    return '你的扩展中没有 $title。';
  }

  @override
  String get remoteButtons => '按键';

  @override
  String get remoteKeyboard => '键盘';

  @override
  String remoteTypeOn(String name) {
    return '输入到 $name';
  }

  @override
  String get remoteTypeHidden => '输入框中已有的内容不会显示在这里。';

  @override
  String get remoteUp => '向上';

  @override
  String get remoteDown => '向下';

  @override
  String get profiles => '用户档案';

  @override
  String get profilesLine => '每个人都有自己的历史和收藏';

  @override
  String get profilesNote => '每个用户档案都有各自的历史、收藏和进度同步服务账户。';

  @override
  String get profilesSwitch => '点击“首页”顶部的头像即可切换。';

  @override
  String get profileSwitch => '切换用户档案';

  @override
  String get profileWho => '谁在看？';

  @override
  String get profileAdd => '添加用户档案';

  @override
  String get profilesEdit => '编辑用户档案';

  @override
  String get profileEdit => '编辑用户档案';

  @override
  String get profileFirst => '用户档案 1';

  @override
  String profileLocked(String name) {
    return '$name，需要 PIN 码';
  }

  @override
  String get profileName => '名称';

  @override
  String get profileNameNeeded => '请输入名称';

  @override
  String profileNameLong(int count) {
    return '最多 $count 个字符';
  }

  @override
  String profilesFull(int count) {
    return '此设备最多可有 $count 个用户档案';
  }

  @override
  String get profilePin => 'PIN 码';

  @override
  String get profilePinAsked => '打开此用户档案时需要输入';

  @override
  String get profilePinChange => '更改 PIN 码';

  @override
  String profilePinOf(String name) {
    return '$name 的 PIN 码';
  }

  @override
  String get profilePinChoose => '设置 PIN 码';

  @override
  String get profilePinAgain => '再次输入 PIN 码';

  @override
  String get profilePinDiffers => '两次输入的 PIN 码不一致。请重新设置。';

  @override
  String get profilePinNote => '4 位数字';

  @override
  String profilePinWrong(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'PIN 码错误。还可以试 $count 次',
    );
    return '$_temp0';
  }

  @override
  String profilePinWait(String time) {
    return 'PIN 码错误次数过多。请在 $time 后重试';
  }

  @override
  String profilePinDigits(int count, int all) {
    return '已输入 $count 位，共 $all 位';
  }

  @override
  String get profilePinDelete => '删除最后一位数字';

  @override
  String get profilePinForgot => '忘记 PIN 码？';

  @override
  String profileForgetTitle(String name) {
    return '从此设备移除用户档案“$name”？';
  }

  @override
  String profileEmptyTitle(String name) {
    return '清空此设备上的用户档案“$name”？';
  }

  @override
  String get profileForgetBody =>
      '忘记的 PIN 码无法查看，也无法跳过。此操作会删除该用户档案在此设备上的历史、收藏、已观看标记，以及进度同步服务的登录信息。';

  @override
  String get profileForget => '移除';

  @override
  String get profileEmpty => '清空';

  @override
  String get profileDelete => '删除用户档案';

  @override
  String profileDeleteTitle(String name) {
    return '删除用户档案“$name”？';
  }

  @override
  String get profilesResetOthers => '此设备上的其他用户档案及其中的所有内容都会被删除。';

  @override
  String get profileDeleteBody =>
      '此操作会删除该用户档案的历史、收藏、已观看标记，以及进度同步服务的登录信息。如果已开启同步，你其他设备上的也会一并删除。';

  @override
  String get profileKeptApart => '各自独立';

  @override
  String get profileOwnHistory => '历史、收藏、已观看标记';

  @override
  String get profileOwnHistoryNote => '每个用户档案各有一份';

  @override
  String get profileOwnTrackers => '进度同步服务账户';

  @override
  String get profileShared => '扩展、下载和应用设置由此设备上的所有人共用。';

  @override
  String get profilePinIsALock => 'PIN 码可防止他人打开用户档案，但不会加密任何内容。';

  @override
  String get profileFaceSmile => '微笑';

  @override
  String get profileFaceLaugh => '大笑';

  @override
  String get profileFaceShades => '墨镜';

  @override
  String get profileFaceSurprise => '惊讶';

  @override
  String get profileFaceSquint => '眯眼笑';

  @override
  String get profileFaceWink => '眨眼';

  @override
  String get profileFaceSleep => '睡觉';

  @override
  String get profileFaceTongue => '吐舌头';

  @override
  String get backupAndSync => '备份与同步';

  @override
  String get backupAndSyncLine => '将数据保存到文件，或从文件恢复';

  @override
  String get backupAndSyncLineBoth => '将数据同步到所有设备，或保存到文件';

  @override
  String get backup => '备份';

  @override
  String get backupSave => '保存备份';

  @override
  String get backupSaveLine => '历史、收藏、扩展和设置都在一个文件中';

  @override
  String get backupRestoreFrom => '从文件恢复';

  @override
  String get backupRestoreFromLine => '恢复前可先查看其中的内容';

  @override
  String get backupUndo => '撤销上次恢复';

  @override
  String get backupUndoLine => '关闭 SkyStream 之前可以撤销';

  @override
  String get backupProtect => '使用密码保护';

  @override
  String get backupOpenNote =>
      '任何拿到此文件的人都能读取其内容。因此，你的登录信息、API 密钥、附加组件地址和扩展保存的数据都不会写入文件。';

  @override
  String get backupSealedNote => '所有内容都会写入文件，包括你的登录信息。没有密码，谁都无法打开。密码无法重置。';

  @override
  String get backupPasswordAgain => '再次输入密码';

  @override
  String backupPasswordShort(int count) {
    return '至少 $count 个字符';
  }

  @override
  String get backupPasswordDiffers => '两次输入的密码不一致';

  @override
  String get backupNobody => '请至少勾选一个用户档案';

  @override
  String get backupSaveShort => '有登录信息或密钥无法读取，因此文件中缺少这些内容。';

  @override
  String get backupSaved => '备份已保存';

  @override
  String get backupSaveFailed => '无法保存备份';

  @override
  String backupNoneFound(String folder) {
    return '$folder 中没有 SkyStream 能看到的备份';
  }

  @override
  String get backupOtherFile => '选择其他文件';

  @override
  String get backupNoWindow => '此设备没有可用于选择文件的窗口。';

  @override
  String get backupNotOne => '此文件不是 SkyStream 备份。';

  @override
  String get backupNewer => '此备份由较新版本的 SkyStream 创建。请先更新应用。';

  @override
  String get backupDamaged => '此备份已损坏或不完整。';

  @override
  String get backupTooLarge => '大小超出了备份的上限。';

  @override
  String get backupOpenHelp => '此备份受密码保护。请输入保存时使用的密码。';

  @override
  String get backupOpen => '打开备份';

  @override
  String get backupWrongPassword => '这不是此备份的密码';

  @override
  String get backupRestore => '恢复';

  @override
  String backupFrom(String system, String date) {
    return '来自 $system 的 SkyStream 备份，$date';
  }

  @override
  String backupFromDate(String date) {
    return 'SkyStream 备份，$date';
  }

  @override
  String get backupTrust => '请只恢复你自己创建或信任的备份。';

  @override
  String get backupHistory => '历史和已观看标记';

  @override
  String backupTitles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 部作品',
    );
    return '$_temp0';
  }

  @override
  String backupEpisodes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 集',
    );
    return '$_temp0';
  }

  @override
  String backupRepositories(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个存储库',
    );
    return '$_temp0';
  }

  @override
  String get backupSettingsHold => '播放器、字幕、网络等';

  @override
  String get backupAccountsHold => '登录信息、密码和 API 密钥';

  @override
  String get backupAccountsNone => '仅包含在有密码的备份中';

  @override
  String get backupNone => '此备份中没有';

  @override
  String get backupHere => '此设备上现有的内容';

  @override
  String get backupKeep => '保留并添加';

  @override
  String get backupKeepNote => '此设备上的所有内容都会保留。两边都有的内容，以较新的为准。';

  @override
  String get backupReplace => '替换';

  @override
  String get backupNotWhole => '此文件有部分内容缺失或无法读取，因此只能添加到现有内容中，不会替换任何内容。';

  @override
  String get backupReplaceNote => '勾选的部分会变得与备份中完全一样。其中备份没有的内容，会从此设备删除。';

  @override
  String get backupReplaceTitle => '替换此设备上的内容？';

  @override
  String get backupCanUndo => '关闭 SkyStream 之前可以撤销。';

  @override
  String get backupRestored => '备份已恢复';

  @override
  String backupAdded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已添加 $count 项',
    );
    return '$_temp0';
  }

  @override
  String backupChanged(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已更改 $count 项',
    );
    return '$_temp0';
  }

  @override
  String backupRemoved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已删除 $count 项',
    );
    return '$_temp0';
  }

  @override
  String get backupNothingNew => '所有内容原本就已在此设备上。';

  @override
  String backupUnread(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '有 $count 项无法读取。',
    );
    return '$_temp0';
  }

  @override
  String backupAddonsByHand(String names) {
    return '请自行重新添加以下存储库和附加组件，它们的地址不在文件中：$names';
  }

  @override
  String get backupStartsAnew => 'SkyStream 现在会重新启动，让登录信息生效。';

  @override
  String get backupRestoreFailed => '部分内容未能恢复。请重试，或在“备份与同步”中撤销。';

  @override
  String get backupUndoTitle => '撤销上次恢复？';

  @override
  String get backupUndoBody =>
      '由备份添加或更改的内容会回到恢复前的状态。你在恢复之后所做的更改会保留。已安装的扩展也会保留。';

  @override
  String get backupUndoKeepsAccounts => '你的登录信息会保持现状，因为恢复前未能全部读取。';

  @override
  String get backupUndone => '已撤销恢复';

  @override
  String get collections => '片单';

  @override
  String get collectionsAllBookmarks => '全部收藏';

  @override
  String get collectionNew => '新建片单';

  @override
  String get collectionAdd => '加入片单';

  @override
  String collectionTitles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 部作品',
      zero: '还没有作品',
    );
    return '$_temp0';
  }

  @override
  String get collectionName => '名称';

  @override
  String collectionNameFault(int count) {
    return '请输入名称，最多 $count 个字符。';
  }

  @override
  String get collectionRename => '重命名';

  @override
  String get collectionChangeOrder => '更改顺序';

  @override
  String get collectionOrderByRemote => '按 OK 选中作品，用方向键移动，再按 OK 放下。';

  @override
  String get fieldPressOk => '按 OK 开始输入';

  @override
  String get collectionOrderByHand => '拖动作品，排成你喜欢的顺序。';

  @override
  String collectionPlace(int number, int count) {
    return '$number/$count';
  }

  @override
  String collectionDeleteAsk(String name) {
    return '删除片单“$name”？';
  }

  @override
  String get collectionDeleteKeeps => '其中的作品会保留在你的收藏中。';

  @override
  String get collectionTakeOut => '从此片单中移除';

  @override
  String collectionAdded(String name) {
    return '已加入“$name”';
  }

  @override
  String collectionTakenOut(String name) {
    return '已从“$name”中移除';
  }

  @override
  String get collectionEmpty => '要添加作品，请在作品的菜单中选择“加入片单”。';

  @override
  String get sync => '同步';

  @override
  String get syncLine => '历史、收藏、已观看标记、扩展和设置。数据离开此设备前会先加密。';

  @override
  String get syncLater => '目前无法连接服务器。应用会自动重试。';

  @override
  String get syncWaiting => '已连接。请在你的另一台设备上也打开 SkyStream，以便将那里的数据同步过来。';

  @override
  String get syncGone =>
      '同步已结束：可能是在另一台设备上结束的，也可能是因为此设备长时间未使用。此设备上的内容会保留。如需继续，请重新开启同步或输入代码。';

  @override
  String get syncTooOld => '另一台设备上的 SkyStream 版本较新。请更新此设备上的 SkyStream，以继续同步。';

  @override
  String get syncStuck => '同步无法继续：此设备的密码存储已锁定，或设备空间已满。应用会自动重试。';

  @override
  String get syncHeld => '同步已暂停，因为 SkyStream 之前未能正常启动。请关闭应用并重新打开，然后再试一次。';

  @override
  String get syncNotKept => '此设备无法保存同步密钥。设备的密码存储可能已锁定：请将其解锁，或重启设备，然后重试。';

  @override
  String get syncKeyUnprotected =>
      '此设备的安全存储无法保存 SkyStream 的同步密钥，因此密钥会保存在应用自己的设置文件中。能读取该文件的人或程序（在 Mac 上，其他程序也可以读取）都可以查看和更改你的设备共享的内容。';

  @override
  String get syncYourDevices => '你的设备';

  @override
  String syncSynced(String when) {
    return '$when同步';
  }

  @override
  String get syncThisDevice => '此设备';

  @override
  String get syncPhone => '手机';

  @override
  String get syncTablet => '平板电脑';

  @override
  String get syncTv => '电视';

  @override
  String get syncComputer => '电脑';

  @override
  String get syncAdd => '添加设备';

  @override
  String get syncAddLine => '显示可供扫描或输入的代码';

  @override
  String get syncPicture => '二维码，旁边有对应的代码';

  @override
  String get syncScan => '用另一台设备扫描此二维码';

  @override
  String syncOrType(String settings, String page, String enter) {
    return '或在那台设备上进入“$settings › $page › $enter”，然后输入此代码：';
  }

  @override
  String get syncOnce => '10 分钟内有效，仅可使用一次';

  @override
  String get syncRanOut => '此代码已过期。';

  @override
  String syncCame(String name) {
    return '$name 已连接';
  }

  @override
  String get syncEnter => '输入代码';

  @override
  String get syncEnterLine => '来自存有你数据的设备';

  @override
  String syncEnterHelp(String settings, String page, String add) {
    return '在存有你数据的设备上，进入“$settings › $page › $add”，然后在这里输入该设备显示的代码。';
  }

  @override
  String get syncConnecting => '正在连接…可能需要几秒钟。';

  @override
  String get syncCodeShort => '代码由 12 位字母和数字组成';

  @override
  String get syncCodeWrong => '此代码无效或已失效。每个代码仅可使用一次，有效期为 10 分钟：请在另一台设备上显示新代码。';

  @override
  String get syncTooMany => '来自你网络的尝试次数过多。请等待 1 小时，然后重试。';

  @override
  String get syncTooManyToday => '今天来自你网络的尝试次数过多。请明天再试。';

  @override
  String get syncFull => '服务器目前没有空间容纳新设备。请改天再试。';

  @override
  String get syncUnreachable => '无法连接服务器。请检查网络连接，或稍后再试。未做任何更改。';

  @override
  String get syncAskTitle => '与此代码对应的设备共享数据？';

  @override
  String get syncAskShared => '从现在起，此设备与此代码对应的设备会互相共享历史、收藏、已观看标记、用户档案、扩展和设置。';

  @override
  String get syncAskHistories => '此设备上的历史会与那些设备上的历史合并，合并后无法再分开。';

  @override
  String syncAskProfile(String name) {
    return '用户档案“$name”会与那些设备上的第一个用户档案合二为一。两者的历史会合并，合并后无法再分开。';
  }

  @override
  String get syncAskStays => '登录信息、密钥、密码和下载内容只留在此设备上。';

  @override
  String get syncAskOwn =>
      '仅当此代码显示在你自己的设备上，并且该设备就在你面前时，才可继续。如果代码是别人发给你的，对方就能看到你观看的内容，还能进行更改，而且对方的扩展会装到此设备上。';

  @override
  String get syncConnect => '连接';

  @override
  String get syncJoined => '已连接。你其他设备上的内容会在后台同步过来。';

  @override
  String get syncAlready => '此设备已在同步';

  @override
  String syncAlreadyLine(String sync) {
    return '要将此设备与其他设备连接，请先在这里关闭“$sync”。';
  }

  @override
  String get syncOffTitle => '关闭同步？';

  @override
  String get syncOffLine =>
      '此设备上的内容会保留在这里，其他设备会在没有此设备的情况下继续同步。你也可以在所有设备上结束同步：届时服务器上保存的数据会被删除。';

  @override
  String get syncOffHere => '仅此设备';

  @override
  String get syncOffAll => '所有设备';

  @override
  String get syncAddons => '需手动添加';

  @override
  String syncAddonsBody(String page, String names) {
    return '它们的地址可能包含个人密钥，因此不会同步。请在“$page”中添加：$names';
  }

  @override
  String get backupOthersToo => '你与此设备同步的其他设备也会随之更改。';

  @override
  String backupSyncIsEasier(String sync) {
    return '要将数据转到另一台设备，使用“$sync”更方便：无需文件。';
  }

  @override
  String get settingsResetEndsSync => '此设备上的同步会结束。你的其他设备会保留已有的内容。';

  @override
  String get backupUndoConfirm => '撤销恢复';

  @override
  String get discordStatus => 'Discord 状态';

  @override
  String get discordStatusLine => '向 Discord 好友显示你正在观看的内容';

  @override
  String get forYou => '为你推荐';

  @override
  String get forYouLine => '首页栏目，根据你的观看记录和收藏推荐';

  @override
  String get notInterested => '不感兴趣';

  @override
  String accountPageHelpOpen(String service) {
    return '打开 $service 的页面并授权 SkyStream。';
  }

  @override
  String get accountPageHelpTv => '用手机扫描二维码，或在任意设备上打开该地址，然后授权 SkyStream。';

  @override
  String accountPageNoBrowser(String address) {
    return '未能打开浏览器。请在任意设备上打开 $address。';
  }

  @override
  String get accountTmdbKeeps => '你的待看列表和评分会保留在 TMDB 上。';

  @override
  String get tmdbWatchlist => 'TMDB 待看列表';

  @override
  String get tmdbWatchlistAdd => '加入 TMDB 待看列表';

  @override
  String get tmdbWatchlistRemove => '从 TMDB 待看列表中移除';

  @override
  String get tmdbWatchlistEmpty => '要添加作品，请在作品的菜单中选择“加入 TMDB 待看列表”。';

  @override
  String get tmdbRate => '在 TMDB 上评分';

  @override
  String get tmdbRatingRemove => '移除评分';

  @override
  String get tmdbRatingRemoved => '已移除评分';

  @override
  String tmdbStars(int count) {
    return '$count 星，满分 10 星';
  }

  @override
  String get debridServiceNames => 'Real-Debrid、AllDebrid、TorBox';

  @override
  String get importNewsDone => '现在全部都在了';

  @override
  String get importNewsNotThisTime => '这次也没有成功';

  @override
  String get importNewsStartsAnew => 'SkyStream 现在会重新启动，以显示转移过来的内容。';

  @override
  String get titleOfflineSaved => '离线 · 显示你已下载的内容';

  @override
  String get server => '服务器';

  @override
  String get serverLineOurs => '同步和观影派对使用 SkyStream 的服务器';

  @override
  String serverLineOwn(String server) {
    return '同步和观影派对使用 $server';
  }

  @override
  String get serverLineNone => '用于同步和观影派对：你自己的服务器';

  @override
  String get serverHelp =>
      'SkyStream 会先加密所有内容，再从此设备发出。如果不想使用 SkyStream 的服务器，你可以免费搭建自己的服务器。';

  @override
  String get serverGuide => '如何搭建';

  @override
  String get serverUse => '使用此服务器';

  @override
  String get serverUseOurs => '使用 SkyStream 的服务器';

  @override
  String get serverWantsHttps => '在家庭网络之外，地址必须以 https:// 开头。';

  @override
  String get serverNotReached => '服务器没有响应。请检查地址和网络连接。';

  @override
  String get serverOther => '此地址上有内容，但不是用于 SkyStream 的服务器。';

  @override
  String get serverUnready => '此服务器尚未完全设置好，或者版本太旧。请在电脑上重新运行它的安装程序。';

  @override
  String get serverMoveTitle => '要离开此设备当前的同步吗？';

  @override
  String get serverMoveBody =>
      '此设备会通过另一个服务器开始新的同步，设备上的内容会保留。你的其他设备会在没有此设备的情况下继续一起同步。之后请把它们添加到新的同步中。';

  @override
  String syncAskServer(String server) {
    return '其他设备通过服务器 $server 同步，而不是 SkyStream 的服务器。此设备之后也会使用该服务器，包括用于观影派对。';
  }

  @override
  String get syncAskServerOurs =>
      '其他设备通过 SkyStream 的服务器同步。此设备之后会重新使用它，包括用于观影派对。';

  @override
  String syncOtherServer(String server) {
    return '如果你的另一台设备使用其他服务器，请先在这里的“$server”中选择同一个。';
  }

  @override
  String syncAddServer(String row, String server) {
    return '如果要手动输入代码，请先在那台设备的“$row”中输入此服务器：$server';
  }

  @override
  String partyAskTitle(String server) {
    return '要连接到 $server 吗？';
  }

  @override
  String get partyAskBody =>
      '这个观影派对不在 SkyStream 的服务器上，而是在某人自己运行的服务器上。运行者能看到你的网络地址以及你何时在场，但看不到片名、名字或消息。只有在你知道是谁邀请了你时才继续。';

  @override
  String partyOn(String server) {
    return '这个观影派对在服务器 $server 上。';
  }

  @override
  String get partyInviteLine => '把邀请发给其他人，或让他们扫描图片。仅有邀请码是不够的。';

  @override
  String get partyInviteCopy => '复制邀请';

  @override
  String partyInvitationLink(String title, String link) {
    return '来 SkyStream 和我一起看 $title 吧。打开此链接，或者在 SkyStream 中打开“设置”，选择“用邀请码加入”，然后把它粘贴到那里：$link';
  }

  @override
  String get partyPasteInvitation => '如果派对在单独的服务器上，请把整个邀请粘贴到这里。';

  @override
  String get partyTryOurs => '在 SkyStream 的服务器上查找';

  @override
  String get titleDownloadOnMobileData => '当前正在使用移动数据。';
}

/// The translations for Chinese, using the Han script (`zh_Hant`).
class AppLocalizationsZhHant extends AppLocalizationsZh {
  AppLocalizationsZhHant() : super('zh_Hant');

  @override
  String get appTitle => 'SkyStream';

  @override
  String get languageName => '繁體中文';

  @override
  String get home => '首頁';

  @override
  String get search => '搜尋';

  @override
  String get explore => '探索';

  @override
  String get exploreAnime => '探索動畫';

  @override
  String get library => '媒體庫';

  @override
  String get settings => '設定';

  @override
  String get extensions => '擴充功能';

  @override
  String get retry => '重試';

  @override
  String get factoryReset => '完全重置';

  @override
  String get startupError => '啟動錯誤';

  @override
  String get general => '一般';

  @override
  String get recordWatchHistory => '記錄觀看紀錄';

  @override
  String get fullScreenMode => '全螢幕';

  @override
  String get defaultHomeScreen => '預設啟動畫面';

  @override
  String get player => '播放器';

  @override
  String get defaultPlayer => '預設播放器';

  @override
  String get leftGesture => '左側手勢';

  @override
  String get rightGesture => '右側手勢';

  @override
  String get doubleTapToSeek => '連點快進/快退';

  @override
  String get swipeToSeek => '滑動快進/快退';

  @override
  String get seekDuration => '快進/快退秒數';

  @override
  String get defaultResizeMode => '預設填充模式';

  @override
  String get hardwareDecoding => '硬體解碼';

  @override
  String get network => '網路';

  @override
  String get dnsOverHttps => 'DNS over HTTPS（DoH）';

  @override
  String get dohProvider => 'DoH 供應商';

  @override
  String get githubProxy => 'GitHub 代理';

  @override
  String get githubProxySubtitle => '透過 jsDelivr 轉送擴充功能下載，以繞過電信業者封鎖。';

  @override
  String get manageExtensions => '管理擴充功能';

  @override
  String get resetDataKeepExtensions => '重置資料 (保留擴充功能)';

  @override
  String get developer => '開發者';

  @override
  String get developerOptions => '開發者選項';

  @override
  String get about => '關於';

  @override
  String get version => '版本';

  @override
  String get openSourceLicences => '開放原始碼授權';

  @override
  String get openSourceLicencesSubtitle => 'SkyStream 是採用 GNU GPL v3 授權的自由軟體';

  @override
  String get appLegalese =>
      'Copyright © 2025–2026 SkyStream 貢獻者。\nSkyStream 是自由軟體：您可以依照 GNU 通用公共授權條款第 3 版的規定，重新散布及修改本軟體。本軟體不提供任何擔保。原始碼位於 github.com/akashdh11/skystream。';

  @override
  String get enabled => '啟用';

  @override
  String get disabled => '停用';

  @override
  String get discord => 'Discord';

  @override
  String get discordSubtitle => '加入我們的伺服器';

  @override
  String get telegram => 'Telegram';

  @override
  String get telegramSubtitle => '加入我們的頻道';

  @override
  String developedBy(String name) {
    return '由 $name 開發';
  }

  @override
  String get system => '跟隨系統';

  @override
  String get dark => '深色';

  @override
  String get light => '淺色';

  @override
  String get later => '稍後再說';

  @override
  String get updateNow => '立即更新';

  @override
  String get save => '儲存';

  @override
  String get cancel => '取消';

  @override
  String get close => '關閉';

  @override
  String get delete => '刪除';

  @override
  String get viewDetails => '查看詳情';

  @override
  String get clearAll => '全部清除';

  @override
  String get all => '全部';

  @override
  String get none => '無';

  @override
  String get confirmDownload => '確認下載';

  @override
  String get downloadNow => '立即下載';

  @override
  String get downloadUnavailable => '目前不可下載';

  @override
  String get selectAnotherSource => '選擇其他來源';

  @override
  String get watchHistoryCleared => '觀看紀錄已清除';

  @override
  String get downloadingUpdate => '正在下載更新…';

  @override
  String updateAvailableTag(String tag) {
    return '可用更新: $tag';
  }

  @override
  String get selectProviderToStart => '選擇供應商以開始';

  @override
  String get continueWatching => '繼續觀看';

  @override
  String get noInternetConnection => '無網路連接';

  @override
  String get goToDownloads => '前往下載';

  @override
  String get selectProvider => '選擇供應商';

  @override
  String get searchHint => '搜尋電影、影集…';

  @override
  String get recentSearches => '最近搜尋';

  @override
  String removeFromSearchHistory(String query) {
    return '從搜尋紀錄中移除「$query」';
  }

  @override
  String get noResultsFound => '找不到結果。';

  @override
  String get popularMovies => '熱門電影';

  @override
  String get popularTVShows => '熱門影集';

  @override
  String get newMovies => '最新電影';

  @override
  String get newTVShows => '最新影集';

  @override
  String get featuredMovies => '精選電影';

  @override
  String get featuredTVShows => '精選影集';

  @override
  String get downloads => '下載內容';

  @override
  String get bookmarks => '我的收藏';

  @override
  String get noDownloadsYet => '尚無下載內容';

  @override
  String get deleteAll => '全部刪除';

  @override
  String get completed => '完成';

  @override
  String get statusFinished => '已完成';

  @override
  String get statusFailed => '失敗';

  @override
  String get statusCanceled => '已取消';

  @override
  String get statusPaused => '已暫停';

  @override
  String get language => '語言';

  @override
  String get english => '英語';

  @override
  String get hindi => '印地語';

  @override
  String get kannada => '卡納達語';

  @override
  String get unknown => '未知';

  @override
  String get on => '開啟';

  @override
  String get off => '停用';

  @override
  String get resetDataSubtitle => '清除設定、收藏與觀看紀錄，保留擴充功能';

  @override
  String get factoryResetSubtitle => '刪除所有資料、設定與擴充功能';

  @override
  String get developerOptionsSubtitle => '偵錯工具與本機播放';

  @override
  String get loading => '載入中…';

  @override
  String get sec => '秒';

  @override
  String get min => '分';

  @override
  String playerRewindSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '倒轉$count秒',
    );
    return '$_temp0';
  }

  @override
  String playerForwardSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '快轉$count秒',
    );
    return '$_temp0';
  }

  @override
  String get builtInPlayer => '內建播放器';

  @override
  String get customNotSet => '自訂 (未設置)';

  @override
  String get left => '左側';

  @override
  String get right => '右側';

  @override
  String size(int size) {
    return '大小: $size';
  }

  @override
  String get background => '背景';

  @override
  String get customDohUrlLabel => '自訂 DoH 位址';

  @override
  String get enterCustomDohUrl => '輸入您的 DoH URL';

  @override
  String get resetDataDialogTitle => '重置資料？';

  @override
  String get resetDataDialogContent => '這將清除設定、我的收藏與觀看紀錄。已安裝的擴充功能不會被刪除。';

  @override
  String get factoryResetDialogTitle => '完全重置？';

  @override
  String get factoryResetDialogContent =>
      '這將刪除所有內容：我的收藏、觀看紀錄、設定，以及所有擴充功能。此動作無法復原。';

  @override
  String get synopsis => '劇情簡介';

  @override
  String get noDescription => '目前無描述。';

  @override
  String get videoAlreadyDownloadedPrompt => '此影片已下載，您想如何操作？';

  @override
  String get playNow => '立即播放';

  @override
  String get upNext => '即將播放';

  @override
  String get no => '否';

  @override
  String get downloadPaused => '下載已暫停';

  @override
  String get downloading => '下載中';

  @override
  String get speed => '速度';

  @override
  String get remaining => '剩餘時間';

  @override
  String get resume => '繼續';

  @override
  String get pause => '暫停';

  @override
  String get subtitles => '字幕';

  @override
  String get options => '選項';

  @override
  String get noSubtitlesFound => '找不到字幕';

  @override
  String get playbackSpeed => '播放速度';

  @override
  String get resetDelay => '重置延遲';

  @override
  String get resetToDefault => '恢復成預設';

  @override
  String get fontSize => '字體大小';

  @override
  String get textColor => '文字顏色';

  @override
  String get backgroundColor => '背景顏色';

  @override
  String get searchSubtitleNameHint => '字幕名稱…';

  @override
  String removeRepoConfirm(String repoName) {
    return '移除 $repoName？';
  }

  @override
  String get addRepository => '新增存儲庫';

  @override
  String get installed => '已完成安裝';

  @override
  String get repositories => '儲存庫';

  @override
  String get install => '安裝';

  @override
  String installFromThisRepositoryTitle(String pluginName) {
    return '從此儲存庫安裝 $pluginName？';
  }

  @override
  String installFromThisRepositoryMessage(
    String source,
    String version,
    String repoName,
  ) {
    return '您現有的擴充功能來自 $source。這會改為安裝 $repoName 提供的版本 $version，之後也只會從 $repoName 取得更新。';
  }

  @override
  String get error => '錯誤';

  @override
  String get ok => '確定';

  @override
  String get movies => '電影';

  @override
  String get series => '影集';

  @override
  String get anime => '動漫';

  @override
  String get liveStreams => '電視直播';

  @override
  String get debug => '偵錯';

  @override
  String get startOver => '重新開始';

  @override
  String get goBack => '返回';

  @override
  String get restartApp => '重新啟動應用程式';

  @override
  String get resolving => '解析中…';

  @override
  String get downloaded => '已下載';

  @override
  String get download => '下載';

  @override
  String get streamUrl => '串流網址';

  @override
  String get play => '播放';

  @override
  String pausedAt(String time) {
    return '暫停於 $time';
  }

  @override
  String get confirmClearHistory => '確定要清除所有觀看紀錄嗎？';

  @override
  String seasonWithNumber(Object number) {
    return '第 $number 季';
  }

  @override
  String get starting => '啟動中…';

  @override
  String percentWatched(int percent) {
    return '已觀看 $percent%';
  }

  @override
  String get sub => '中字';

  @override
  String get dub => '配音';

  @override
  String playEpisode(String label, Object season, Object episode) {
    return '$label S$season E$episode';
  }

  @override
  String playEpisodeOnly(String label, int episode) {
    return '$label E$episode';
  }

  @override
  String get debugTools => '偵錯工具';

  @override
  String get playLocalVideo => '播放本機影片';

  @override
  String get playLocalVideoSubtitle => '播放裝置上的影片';

  @override
  String get streamUrlSubtitle => '播放網路網址';

  @override
  String get streamTorrent => '播放種子';

  @override
  String get streamTorrentSubtitle => '選擇本機種子檔案播放';

  @override
  String get enterVideoUrlHint => '輸入影片網址 (http, magnet 等)';

  @override
  String get networkStream => '網路串流';

  @override
  String removedFromHistory(String title) {
    return '已從歷史紀錄中移除 $title';
  }

  @override
  String get custom => '自訂';

  @override
  String get removeFromHistory => '從歷史紀錄中移除';

  @override
  String get live => '直播';

  @override
  String get volume => '音量';

  @override
  String get decrease => '減少';

  @override
  String get increase => '增加';

  @override
  String get brightness => '亮度';

  @override
  String get fit => '適應';

  @override
  String get zoom => '填滿';

  @override
  String get stretch => '拉伸';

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
    return '為 $playerName 選擇來源';
  }

  @override
  String get goToExtensions => '前往擴充功能';

  @override
  String get availableSources => '可用來源';

  @override
  String get seasons => '季';

  @override
  String get episodes => '集';

  @override
  String get selectSourceToPlay => '在「可用來源」中選擇來源即可播放。';

  @override
  String episodeCountOnly(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString 集';
  }

  @override
  String get noEpisodesFound => '找不到集數';

  @override
  String get local => '本機';

  @override
  String get remote => '遠端';

  @override
  String get torrent => '種子';

  @override
  String get unlock => '解鎖';

  @override
  String get lock => '鎖定';

  @override
  String get sources => '來源';

  @override
  String get tracks => '音軌/字幕軌';

  @override
  String get content => '內容';

  @override
  String get stats => '數據統計';

  @override
  String get resize => '縮放';

  @override
  String get next => '下一個';

  @override
  String get previous => '上一個';

  @override
  String get pip => '子母畫面';

  @override
  String get rotate => '旋轉';

  @override
  String get windowed => '視窗化';

  @override
  String get fullscreen => '全屏';

  @override
  String get movieDetails => '電影詳情';

  @override
  String get showDetails => '影集詳情';

  @override
  String get tagline => '宣傳語';

  @override
  String get status => '狀態';

  @override
  String get releaseDate => '上映日期';

  @override
  String get firstAirDate => '首播日期';

  @override
  String get originalLanguage => '原始語言';

  @override
  String get originCountry => '出品國家';

  @override
  String get budgetLabel => '預算';

  @override
  String get revenueLabel => '票房收入';

  @override
  String get paused => '暫停中';

  @override
  String get watched => '已觀看';

  @override
  String get watching => '正在觀看';

  @override
  String get lastWatched => '最後觀看';

  @override
  String get movie => '電影';

  @override
  String get director => '導演';

  @override
  String get creator => '原創者';

  @override
  String get showMore => '顯示更多';

  @override
  String get showLess => '收起';

  @override
  String get viewAll => '查看全部';

  @override
  String get serverError => '伺服器錯誤，請稍後重試。';

  @override
  String get generalError => '發生錯誤，請重試。';

  @override
  String get skip => '跳過';

  @override
  String get skipIntro => '略過片頭';

  @override
  String get skipOutro => '略過片尾';

  @override
  String get skipRecap => '略過前情提要';

  @override
  String get goLive => '進入直播';

  @override
  String get dismiss => '關閉';

  @override
  String get trying => '重試中';

  @override
  String get failed => '失敗';

  @override
  String get selected => '已選擇';

  @override
  String get playing => '播放中';

  @override
  String get pending => '等待中';

  @override
  String get openSubtitles => 'OpenSubtitles';

  @override
  String get subDl => 'SubDL';

  @override
  String get subSource => 'SubSource';

  @override
  String get unmeteredQualityPreference => 'Wi-Fi 與有線網路畫質偏好';

  @override
  String get mobileQualityPreference => '行動網路畫質偏好';

  @override
  String get anyNoPreference => '不限（無偏好）';

  @override
  String get accounts => '帳戶';

  @override
  String get connectionFailed => '連線失敗';

  @override
  String get username => '使用者名稱';

  @override
  String get password => '密碼';

  @override
  String get apiKey => 'API 金鑰';

  @override
  String get email => '電子郵件';

  @override
  String get openSubtitlesAuthSubtitle => '輸入您的帳戶登入資訊，即可獲得更高的使用額度和無廣告字幕。';

  @override
  String get subDlAuthSubtitle => '直接輸入您的 SubDL API 金鑰，或在下方使用您的帳戶登入資訊取得。';

  @override
  String get subSourceAuthSubtitle =>
      'SubSource 無需設定即可使用，但您可以加入自己的官方 API 金鑰來取代預設金鑰，以提高可靠性。';

  @override
  String get qualityNotGuaranteed =>
      '畫質無法保證。來源會依此偏好排序；提供多種畫質的來源會以此畫質播放，沒有時則採用最接近的較低畫質。實際播放情況取決於供應商提供的內容。';

  @override
  String get keepSourcesOriginalOrder => '保持來源的原始順序';

  @override
  String get openLink => '開啟連結';

  @override
  String get diagnostics => '診斷';

  @override
  String get viewLogs => '查看記錄';

  @override
  String get viewLogsSubtitle => '查看應用程式活動與錯誤';

  @override
  String get clearCache => '清除圖片與影片快取';

  @override
  String get clearCacheSubtitle => '釋放圖片與影片快取佔用的儲存空間';

  @override
  String get clearCacheDialogTitle => '清除快取？';

  @override
  String get clearCacheDialogContent =>
      '這將刪除快取的圖片與影片檔案。您的下載內容、設定、觀看紀錄與擴充功能都會保留。';

  @override
  String get clearCacheNow => '清除快取';

  @override
  String get cacheCleared => '快取已清除';

  @override
  String get calculating => '計算中…';

  @override
  String get playerControls => '播放器控制項';

  @override
  String get playerControlsSubtitle => '顯示或隱藏播放器的控制按鈕';

  @override
  String get showPip => '子母畫面按鈕';

  @override
  String get showResize => '縮放按鈕';

  @override
  String get showRotate => '旋轉按鈕';

  @override
  String get showPlaybackSpeed => '播放速度按鈕';

  @override
  String get showVolume => '音量按鈕';

  @override
  String get showEpisodeNavigation => '上一集/下一集按鈕';

  @override
  String get playerNothingToPlay => '沒有可播放的內容。';

  @override
  String playerCouldNotLoadSources(String error) {
    return '無法載入來源：$error';
  }

  @override
  String get playerResolutionCancelled => '已取消。';

  @override
  String get playerNoStreamsFound => '找不到來源。';

  @override
  String get playerDrmWidevine => '此來源使用 Widevine DRM，需要此播放器沒有的授權模組。';

  @override
  String get playerDrmPlayReady => '此來源使用 PlayReady DRM，需要此播放器沒有的授權模組。';

  @override
  String get playerDrmLicenceServer => '此來源需要授權伺服器的解密金鑰，但伺服器沒有提供可用的金鑰。';

  @override
  String get playerDrmUnknown => '此來源已加密，且沒有可用的解密金鑰。';

  @override
  String playerPlaybackFailed(String error) {
    return '播放失敗：$error';
  }

  @override
  String playerNoSourcesPlayable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 個來源都無法播放。',
      one: '唯一的來源無法播放。',
    );
    return '$_temp0';
  }

  @override
  String playerNoSourcesPlayableWithReason(int count, String reason) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 個來源都無法播放：$reason',
      one: '唯一的來源無法播放：$reason',
    );
    return '$_temp0';
  }

  @override
  String get playerPreparingTorrent => '正在準備種子…';

  @override
  String playerTorrentPeers(
    int connected,
    int total,
    String speed,
    String loaded,
  ) {
    return '$connected/$total 個節點 · $speed · 已載入 $loaded';
  }

  @override
  String get playerReasonTorrentNotPrepared => '無法準備種子';

  @override
  String get playerReasonNoPlayableAddress => '來源沒有可播放的網址';

  @override
  String get playerReasonLiveFeedDropped => '直播訊號多次中斷';

  @override
  String get playerReasonStreamEndedEarly => '影片提前結束';

  @override
  String get playerReasonPlaybackError => '播放錯誤';

  @override
  String get playerReasonSourceStoppedResponding => '來源停止回應';

  @override
  String get playerReasonSourceNeverStarted => '來源一直沒有開始播放';

  @override
  String get playerReasonNetworkDropped => '網路中斷';

  @override
  String get playerSourceReachable => '可連線';

  @override
  String get playerReasonStreamEndedBeforePlaying => '影片還沒播放就已結束';

  @override
  String playerFinished(String title) {
    return '您已看完「$title」';
  }

  @override
  String get playerReconnecting => '重新連線中…';

  @override
  String get playerWaitingForNetwork => '正在等待網路…';

  @override
  String get torrentStats => '種子統計';

  @override
  String get original => '原始大小';

  @override
  String playerTrackNumber(int id) {
    return '軌道 $id';
  }

  @override
  String get subtitleDelay => '字幕延遲';

  @override
  String get playerSourceRestoredPrevious => '該來源無法播放，已恢復先前的來源。';

  @override
  String get playerTorrentFileNotReady => '該檔案還沒準備好，暫時無法播放。';

  @override
  String get torrentFiles => '種子內的檔案';

  @override
  String get audio => '音訊';

  @override
  String get noAudioTracksReported => '影片沒有提供音軌資訊';

  @override
  String get loadSubtitleFile => '載入字幕檔';

  @override
  String get searchSubtitlesOnline => '線上搜尋';

  @override
  String get subtitleLanguage => '字幕語言';

  @override
  String subtitleSearchFailed(String error) {
    return '搜尋失敗：$error';
  }

  @override
  String get subtitleSearchPrompt => '搜尋片名即可尋找字幕。';

  @override
  String get noSubtitlesFoundTryAnother => '找不到字幕。請嘗試其他片名或語言，或檢查網路連線。';

  @override
  String get seedsPeers => '做種者 / 節點';

  @override
  String get subtitleAppearanceNote => '變更會立即生效。播放影片時，也可以在播放器「字幕」分頁的「字幕樣式」中調整。';

  @override
  String get textSize => '文字大小';

  @override
  String get subtitleTextColour => '文字顏色';

  @override
  String get resetSubtitleAppearance => '重置字幕外觀';

  @override
  String get resetSubtitleAppearanceSubtitle => '恢復為大小 22 的白色文字';

  @override
  String get subtitlePreviewSample => '天地玄黃，宇宙洪荒';

  @override
  String get colorWhite => '白色';

  @override
  String get colorYellow => '黃色';

  @override
  String get colorCyan => '青色';

  @override
  String get colorGreen => '綠色';

  @override
  String get colorMagenta => '洋紅色';

  @override
  String get colorRed => '紅色';

  @override
  String get colorBlack => '黑色';

  @override
  String get colorDarkGrey => '深灰色';

  @override
  String get subtitleStyle => '字幕樣式';

  @override
  String get subtitleBackgroundOpacity => '背景不透明度';

  @override
  String get subtitleOutline => '外框';

  @override
  String get subtitleOutlineNone => '無';

  @override
  String get subtitleOutlineThin => '細';

  @override
  String get subtitleOutlineNormal => '一般';

  @override
  String get subtitleOutlineThick => '粗';

  @override
  String get subtitlePosition => '位置';

  @override
  String get subtitlePositionBottom => '底部';

  @override
  String subtitlePositionRaised(int percent) {
    return '+$percent%';
  }

  @override
  String get subtitleBold => '粗體';

  @override
  String get subtitleFont => '字型';

  @override
  String get subtitleFontDefault => '預設';

  @override
  String get subtitleFontSerif => '襯線字型';

  @override
  String get subtitleFontMonospace => '等寬字型';

  @override
  String get subtitleTextOpacity => '文字不透明度';

  @override
  String subtitlePercent(int percent) {
    return '$percent%';
  }

  @override
  String get subtitleEncoding => '編碼';

  @override
  String get subtitleEncodingAuto => '自動';

  @override
  String get subtitleEncodingCentralEuropean => '中歐';

  @override
  String get subtitleEncodingCyrillic => '斯拉夫文';

  @override
  String get subtitleEncodingWestern => '西歐';

  @override
  String get subtitleEncodingGreek => '希臘文';

  @override
  String get subtitleEncodingTurkish => '土耳其文';

  @override
  String get subtitleEncodingHebrew => '希伯來文';

  @override
  String get subtitleEncodingArabic => '阿拉伯文';

  @override
  String get subtitleEncodingBaltic => '波羅的海';

  @override
  String get subtitleEncodingVietnamese => '越南文';

  @override
  String get stepperDecrease => '減少';

  @override
  String get stepperIncrease => '增加';

  @override
  String get playerNowPlaying => '正在播放';

  @override
  String get playerQualityFilterDropped => '沒有符合您畫質偏好的來源，因此列出所有來源。';

  @override
  String playerSeeders(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 個做種者',
    );
    return '$_temp0';
  }

  @override
  String get playerFiles => '檔案';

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
    return '$count 分鐘';
  }

  @override
  String get audioDelay => '音訊延遲';

  @override
  String get subtitleSearchTitleFallback => '沒有與此作品 ID 相符的結果，改為顯示片名相符的結果。';

  @override
  String get subtitleSearchSeasonFallback => '找不到這一集的字幕。以下是整季的字幕，請核對檔名中的集數。';

  @override
  String get sourcesSearching => '正在搜尋抓取器…';

  @override
  String get sourcesEmptyFiltered => '沒有符合目前篩選條件的來源。';

  @override
  String get sourcesEmptyAllFailed => '所有抓取器都失敗了。請檢查網路連線或更新抓取器。';

  @override
  String sourcesEmptySomeFailed(int failed, int total) {
    return '找不到來源。$total 個抓取器中有 $failed 個失敗。';
  }

  @override
  String get sourcesEmptyNothingFound => '你的抓取器都沒有此片。';

  @override
  String get subtitleDefault => '預設字幕';

  @override
  String get subtitleDefaultAuto => '自動';

  @override
  String get subtitleDefaultAutoDetail => '影片會以來源選定的字幕開始播放；如果來源提供您的字幕語言，則優先使用。';

  @override
  String get subtitleDefaultOffDetail => '影片開始播放時不顯示字幕。您仍可從播放器的「字幕」選單開啟。';

  @override
  String get audioLanguage => '音訊語言';

  @override
  String get audioLanguageAuto => '自動';

  @override
  String get audioLanguageAutoDetail => '影片會以來源選定的音訊開始播放。';

  @override
  String get networkBuffer => '網路緩衝';

  @override
  String playerGettingLinks(String plugin) {
    return '正在從 $plugin 取得來源…';
  }

  @override
  String get playerSourceChecking => '檢查中…';

  @override
  String get playerSourceOpening => '開啟中…';

  @override
  String get playerSourceNotChecked => '未檢查';

  @override
  String get playerReasonNoAnswer => '連結沒有回應';

  @override
  String get playerSourceUnplayable => '無法播放';

  @override
  String get playerSourceCannotSeek => '無法快轉';

  @override
  String get playerSourceNotVideo => '不是影片';

  @override
  String get nuvioPlugins => 'Nuvio 外掛程式';

  @override
  String get stremioAddons => 'Stremio 附加元件';

  @override
  String get addonSourcesSearchTooltip => '在來源中搜尋';

  @override
  String get addonSourcesCloseSearchTooltip => '關閉搜尋';

  @override
  String get addonSourcesSearchHint => '附加元件、供應商、畫質…';

  @override
  String get cloudStream => 'CloudStream';

  @override
  String get searchTagSkyStream => 'SkyStream';

  @override
  String get searchTagStremio => 'Stremio';

  @override
  String get searchTagNuvio => 'Nuvio';

  @override
  String get cloudStreamExtensions => 'CloudStream 擴充功能';

  @override
  String get cloudStreamExtensionsSubtitle => '安裝及管理 CloudStream（.cs3）擴充功能';

  @override
  String get cloudStreamOn => '已安裝擴充功能的供應商會顯示在首頁、搜尋和供應商清單中。';

  @override
  String get cloudStreamOff =>
      '已停用：不會載入任何 CloudStream 擴充功能，這些擴充功能的供應商也不會顯示在任何地方。已安裝的項目都會保留。';

  @override
  String cloudStreamUpdatesAvailable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '有 $count 個更新',
    );
    return '$_temp0';
  }

  @override
  String get cloudStreamRemove => '移除';

  @override
  String cloudStreamProviders(String names) {
    return '供應商：$names';
  }

  @override
  String get cloudStreamUpdate => '更新';

  @override
  String cloudStreamUninstalled(String name) {
    return '已移除 $name';
  }

  @override
  String get clearanceVerify => '驗證';

  @override
  String checksCheckingAll(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '正在自動處理 $count 個網站的真人驗證…',
    );
    return '$_temp0';
  }

  @override
  String checksNeedYou(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 個網站要求真人驗證',
    );
    return '$_temp0';
  }

  @override
  String checksCleared(int count) {
    return '$count 個已通過';
  }

  @override
  String checksChecking(int count) {
    return '$count 個驗證中';
  }

  @override
  String checksFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 個無法驗證',
    );
    return '$_temp0';
  }

  @override
  String checksOpening(String site) {
    return '正在開啟 $site 的驗證…';
  }

  @override
  String get checksVerifyAll => '全部驗證';

  @override
  String get checksShow => '顯示網站';

  @override
  String get checksHide => '隱藏網站';

  @override
  String get checkStateNeedsYou => '需要您快速驗證一下';

  @override
  String get checkStateCleared => '已通過';

  @override
  String get checkStateSearchingAgain => '已通過 · 重新搜尋中…';

  @override
  String get checkStateUnreachable => '無法連線至網站';

  @override
  String get checkStateBlocked => '遭網站封鎖；請嘗試關閉 VPN';

  @override
  String checkStateSentElsewhere(String host) {
    return '瀏覽器被導向 $host；擴充功能可能需要更新';
  }

  @override
  String get checkStateStillNotCleared => '仍未通過';

  @override
  String get checkStateOutdated => '請更新 Android System WebView 以通過此網站的驗證';

  @override
  String get checkStateTooOld => '這台裝置的瀏覽器太舊，無法通過此網站的驗證';

  @override
  String get checkStateIneffective => '驗證已通過，但此網站仍拒絕 SkyStream。請過幾分鐘再試。';

  @override
  String get checkStateKeepsAsking => '此網站不斷要求驗證。請稍後再試，或關閉 VPN 再試。';

  @override
  String get checkUpdateWebView => '更新';

  @override
  String get checkAskAgain => '再次詢問';

  @override
  String get checkQuietNote => '不會自動開啟';

  @override
  String checkMovedFrom(String site) {
    return '原為 $site';
  }

  @override
  String get checkCloudStreamExtension => '某個 CloudStream 擴充功能';

  @override
  String checkLineChecking(String site, int seconds) {
    return '正在自動處理 $site 的真人驗證… $seconds 秒';
  }

  @override
  String checkLineNeedsYou(String site) {
    return '$site 要求簡單的真人驗證';
  }

  @override
  String get extensionSheetCantShow => 'SkyStream 還無法顯示此部分。';

  @override
  String get extensionSheetClose => '關閉';

  @override
  String get extensionSheetForceClose => '強制關閉';

  @override
  String get extensionSheetMore => '更多';

  @override
  String extensionSheetError(String error) {
    return '擴充功能無法完成此操作：$error';
  }

  @override
  String get extensionSheetFieldHint => '在此輸入';

  @override
  String get extensionCopied => '已複製';

  @override
  String get extensionOpenLink => '開啟連結';

  @override
  String get swipeAgainToBoost => '再次向上滑動即可超過 100%';

  @override
  String get showStatusOngoing => '連載中';

  @override
  String get showStatusCompleted => '已完結';

  @override
  String get comingSoon => '即將推出';

  @override
  String episodeAirsOn(String date) {
    return '$date 播出';
  }

  @override
  String seasonNumberAndName(Object number, String name) {
    return '第 $number 季：$name';
  }

  @override
  String castLine(String names) {
    return '演員：$names';
  }

  @override
  String get actorRoleMain => '主要';

  @override
  String get actorRoleSupporting => '配角';

  @override
  String get actorRoleBackground => '路人';

  @override
  String get playerQuality => '畫質';

  @override
  String get playerQualityAuto => '自動';

  @override
  String playerQualityAutoPlaying(String height) {
    return '自動 · $height';
  }

  @override
  String get networkBufferAuto => '自動（建議）';

  @override
  String get networkBufferAutoHint => '依每部影片的位元率與這台裝置的記憶體決定大小。';

  @override
  String get devQoeLog => 'QoE 記錄';

  @override
  String get devQoeLogSubtitle => '將播放時間寫入應用程式記錄';

  @override
  String get playerGoLive => '前往直播';

  @override
  String playerBehindLive(String time) {
    return '落後直播 $time';
  }

  @override
  String devDisplayReadout(int width, int height, String ratio) {
    return '畫面：$width × $height dp（$ratio×）';
  }

  @override
  String get windowMinimize => '最小化';

  @override
  String get windowMaximize => '最大化';

  @override
  String get windowRestore => '還原';

  @override
  String get windowStayOnTop => '最上層顯示';

  @override
  String get menuWindow => '視窗';

  @override
  String get menuStayOnTop => '最上層顯示';

  @override
  String get menuDisableStayOnTop => '取消最上層顯示';

  @override
  String get migrationTitle => '正在更新您的媒體庫';

  @override
  String get migrationBody => '這只會在更新後進行一次。您的觀看紀錄、收藏、下載內容與設定都會一併保留。';

  @override
  String migrationProgress(int step, int steps) {
    return '第 $step 步，共 $steps 步';
  }

  @override
  String get migrationStalled => '前兩次都沒有完成媒體庫更新。';

  @override
  String get storageNewerTitle => '此媒體庫來自較新版本的 SkyStream';

  @override
  String get storageNewerBody => '請安裝最新版 SkyStream 來開啟。這台裝置上的內容都沒有變更。';

  @override
  String get safeStartNotice => 'SkyStream 兩次啟動失敗，因此這次啟動沒有載入擴充功能。';

  @override
  String get extensionsOffThisLaunch => '應用程式先前未能正常啟動，因此這次啟動不使用擴充功能。下次啟動時會再載入。';

  @override
  String get checkForUpdates => '檢查更新';

  @override
  String get addAddon => '新增附加元件';

  @override
  String get switchOn => '啟用';

  @override
  String get switchOff => '停用';

  @override
  String get catalogLastCheckFailed => '上次檢查失敗';

  @override
  String get catalogErrorNotARepository => '該網址不是儲存庫';

  @override
  String get catalogErrorUnreachable => '無法連上';

  @override
  String get catalogErrorNeedsPerson => '網站要求真人驗證：請開啟網站並完成驗證';

  @override
  String get catalogErrorTooLarge => '檔案太大，無法載入';

  @override
  String get catalogErrorBadArchive => '下載的檔案不是可用的外掛程式';

  @override
  String get catalogErrorIncompatible => '與此版本的應用程式不相容';

  @override
  String get catalogErrorAlreadyAdded => '已經新增過了';

  @override
  String get catalogErrorSystemOff => '請先啟用 CloudStream';

  @override
  String get catalogErrorNotListed => '儲存庫已不再列出此項目';

  @override
  String get catalogErrorNameClash => '其中兩個抓取器使用相同的檔名';

  @override
  String get catalogErrorUnexpected => '發生錯誤';

  @override
  String get repositoryGeneric => '儲存庫';

  @override
  String get addonGeneric => '附加元件';

  @override
  String extensionsNewRepositoriesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 個新儲存庫',
    );
    return '$_temp0';
  }

  @override
  String get searchNoExtensions => '新增擴充功能後即可搜尋';

  @override
  String get searchSectionLoadFailed => '無法載入';

  @override
  String get extensionFailedTimeout => '回應時間太長';

  @override
  String get extensionFailedCheck => '網站要求真人驗證';

  @override
  String get extensionFailedOffline => '無法連線';

  @override
  String get extensionCutShort => '在回應前就已停止';

  @override
  String get titleMissing => '此作品的擴充功能未安裝或已停用';

  @override
  String get titleExtensionFailed => '此作品的擴充功能無法載入';

  @override
  String get titleWaiting => '正在等待此作品的擴充功能載入';

  @override
  String get titleNotDescribed => '沒有附加元件能提供此作品的資訊';

  @override
  String get noStreamsFound => '找不到來源';

  @override
  String get checkingDebrid => '正在檢查 Debrid…';

  @override
  String get titleNeedsTmdbKey => '此作品需要 TMDB 金鑰';

  @override
  String get titleTmdbKeyRefused => 'TMDB 拒絕了金鑰';

  @override
  String get titleNoDetails => '沒有此作品的詳細資訊';

  @override
  String get titleNotLinked => '此動漫在 TMDB 沒有對應的作品，因此找不到來源';

  @override
  String get gridEmpty => '沒有可顯示的內容';

  @override
  String get gridLoadFailed => '無法載入此清單';

  @override
  String get gridMoreFailed => '無法載入更多';

  @override
  String get gridUnavailable => '無法使用此清單';

  @override
  String get chooseProvider => '選擇供應商';

  @override
  String get homeFirstRunTitle => '新增供應商即可開始觀看';

  @override
  String get homeFirstRunBody => 'SkyStream 本身不含任何內容。內容由供應商提供，供應商則來自您新增的儲存庫。';

  @override
  String get homeStepAddRepository => '新增儲存庫';

  @override
  String get homeStepInstallProvider => '安裝供應商';

  @override
  String get homeSelectBody => '選擇要顯示在首頁的供應商，或從「擴充功能」安裝。';

  @override
  String get homeNothingTitle => '首頁沒有內容';

  @override
  String get homeNothingBody => '這裡沒有顯示任何供應商。請選擇一個，或到「探索」尋找作品。';

  @override
  String get exploreTitles => '探索作品';

  @override
  String homeUnavailableTitle(String provider) {
    return '$provider 無法使用';
  }

  @override
  String get homeUnavailableBody => '此供應商可能已被移除、停用或載入失敗。首頁會保留您的選擇。';

  @override
  String homeLoadFailedTitle(String provider) {
    return '無法載入 $provider';
  }

  @override
  String get youreOffline => '您目前離線';

  @override
  String get wifiSignInTitle => '此 Wi-Fi 需要先登入';

  @override
  String get wifiSignInBody => '登入之前無法載入任何內容。';

  @override
  String get wifiSignInOpen => '登入 Wi-Fi';

  @override
  String get wifiSignInNotOpened => '無法開啟登入頁面。請開啟裝置的 Wi-Fi 設定。';

  @override
  String homeProviderEmpty(String provider) {
    return '$provider 沒有可顯示的內容';
  }

  @override
  String get homeOfflineSaved => '離線 · 顯示上次載入的作品';

  @override
  String get homeUpdateFailedSaved => '無法更新 · 顯示上次載入的作品';

  @override
  String get homeOneProviderAtATime => '首頁一次只顯示一個供應商';

  @override
  String get homeShowNothing => '首頁不顯示任何內容';

  @override
  String get searchProviders => '搜尋供應商';

  @override
  String get addToBookmarks => '加入收藏';

  @override
  String get removeFromBookmarks => '取消收藏';

  @override
  String get bookmarkAddFailed => '無法加入收藏';

  @override
  String get moreOptions => '更多選項';

  @override
  String get keyHintEnter => 'Enter';

  @override
  String get keyHintDelete => 'Del';

  @override
  String homeSlidePosition(int number, int count) {
    return '第 $number 部，共 $count 部';
  }

  @override
  String get homePauseSlideshow => '暫停輪播';

  @override
  String get homePlaySlideshow => '播放輪播';

  @override
  String get homeMoreInfo => '更多資訊';

  @override
  String get viewDetailsAction => '查看詳情';

  @override
  String get clearWatchHistoryTitle => '清除觀看紀錄？';

  @override
  String get clearWatchHistoryBody =>
      '這會將您看過的所有內容從「觀看紀錄」和「繼續觀看」中移除。收藏與下載內容會保留。';

  @override
  String homeMinutesLeft(int minutes) {
    return '剩餘 $minutes 分鐘';
  }

  @override
  String get homeLiveChannel => '直播頻道';

  @override
  String get removeFromHistoryAction => '從觀看紀錄中移除';

  @override
  String get removeFromTraktAction => '從 Trakt 移除';

  @override
  String get syncedFromTrakt => '已從 Trakt 同步';

  @override
  String removeFromTraktTitle(String title) {
    return '從 Trakt 移除「$title」？';
  }

  @override
  String get removeFromTraktBody =>
      '這會從您的 Trakt 帳戶移除此作品的觀看進度，所有與該帳戶同步的裝置都會受到影響。這台裝置上的觀看紀錄會保留。';

  @override
  String get syncedRemoveFailed => '無法從 Trakt 移除';

  @override
  String searchResultsFor(String query) {
    return '「$query」的搜尋結果';
  }

  @override
  String get searchScopeAll => '所有供應商';

  @override
  String searchOnlyProvider(String provider) {
    return '僅限 $provider';
  }

  @override
  String get searchClearQuery => '清除搜尋';

  @override
  String get searchChipPending => '…';

  @override
  String get searchChipNone => '· 無結果';

  @override
  String get searchChipFailed => '失敗';

  @override
  String get searchChipFailedRetry => '失敗 · 重試';

  @override
  String searchChipCutShortRetry(int count) {
    return '$count · 重試';
  }

  @override
  String searchChipLabelResults(String provider, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 個結果',
    );
    return '$provider，$_temp0';
  }

  @override
  String searchChipLabelSearching(String provider) {
    return '$provider，搜尋中';
  }

  @override
  String searchChipLabelNone(String provider) {
    return '$provider，找不到結果';
  }

  @override
  String searchChipLabelFailed(String provider) {
    return '$provider，無法搜尋';
  }

  @override
  String searchChipLabelFailedRetry(String provider) {
    return '$provider，無法搜尋。重試';
  }

  @override
  String searchChipLabelCutShortRetry(String provider, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 個結果',
    );
    return '$provider，目前有 $_temp0。重試';
  }

  @override
  String searchSectionResults(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 個結果',
    );
    return '$_temp0';
  }

  @override
  String get searchTypeLive => '直播';

  @override
  String searchHitCaption(String type, String year) {
    return '$type · $year';
  }

  @override
  String get searchIdleTitle => '在您的供應商中搜尋';

  @override
  String searchNoResultsFor(String query) {
    return '找不到「$query」的結果';
  }

  @override
  String get searchAllProviders => '在所有供應商中搜尋';

  @override
  String get searchFailedTitle => '搜尋失敗';

  @override
  String get searchSuggestions => '建議';

  @override
  String get searchClearRecents => '清除';

  @override
  String get searchClearRecentsTitle => '清除最近搜尋？';

  @override
  String get searchClearRecentsBody => '「搜尋」和「探索」中的最近搜尋都會一併清除。';

  @override
  String searchFillSuggestion(String title) {
    return '將「$title」填入搜尋欄';
  }

  @override
  String get clearRecentSearches => '清除最近搜尋';

  @override
  String get searchBackClears => '返回鍵：清除搜尋';

  @override
  String get letterGridSpace => '空格';

  @override
  String get letterGridBackspace => '刪除前一個字';

  @override
  String get letterGridKeyboard => '系統鍵盤';

  @override
  String get exploreFilters => '篩選';

  @override
  String exploreFiltersActive(int count) {
    return '篩選，已套用 $count 項';
  }

  @override
  String get exploreGenre => '類型';

  @override
  String get exploreYear => '年份';

  @override
  String get exploreRating => '評分';

  @override
  String get exploreTitleLanguage => '片名語言';

  @override
  String get exploreAnyGenre => '不限類型';

  @override
  String get exploreAnyYear => '不限年份';

  @override
  String get exploreAnyRating => '不限評分';

  @override
  String exploreRatingAtLeast(int rating) {
    return '$rating 星以上';
  }

  @override
  String exploreLanguageChip(String language) {
    return '語言：$language';
  }

  @override
  String exploreTitleLanguageChip(String language) {
    return '片名語言：$language';
  }

  @override
  String get exploreClear => '清除';

  @override
  String get exploreDone => '完成';

  @override
  String get exploreRemoveFilter => '移除篩選條件';

  @override
  String get exploreTitleRomaji => '羅馬拼音';

  @override
  String get exploreTitleNative => '原文';

  @override
  String get exploreTrendingTvShows => '本週熱門影集';

  @override
  String get exploreAiringToday => '今日播出';

  @override
  String get exploreAnimeTrending => '現正熱門';

  @override
  String get exploreAnimeAiredRecently => '最近開播';

  @override
  String get exploreAnimeTopSeason => '本季最佳';

  @override
  String get exploreAnimeBestLastSeason => '上季最佳';

  @override
  String get exploreNeedsTmdbKey => '「探索」需要 TMDB 金鑰';

  @override
  String get exploreNeedsTmdbKeyHint => '電影與影集來自 TMDB。動漫與 Stremio 不需要金鑰。';

  @override
  String get exploreRowFailed => '無法載入此區塊';

  @override
  String get exploreLoadFailed => '無法載入「探索」';

  @override
  String exploreRated(String score) {
    return '★ $score';
  }

  @override
  String get titleTmdbUnreachable => '無法連線至 TMDB，因此找不到來源';

  @override
  String get sourcesCached => '雲端快取';

  @override
  String get sourcesOpensApp => '外部應用程式';

  @override
  String get libraryHistory => '觀看紀錄';

  @override
  String get libraryNoDownloadsHint => '您下載的電影與影集可以在這裡播放，離線時也可以。';

  @override
  String get libraryNoBookmarks => '尚無收藏';

  @override
  String get libraryNoBookmarksHint => '在作品的詳情頁面加入收藏後，就會顯示在這裡。';

  @override
  String get libraryNoHistory => '這裡還沒有內容';

  @override
  String get libraryNoHistoryHint => '您看過的內容會顯示在這裡。';

  @override
  String get libraryDownloadsFailed => '無法載入您的下載內容';

  @override
  String get libraryBookmarksFailed => '無法載入您的收藏';

  @override
  String get libraryHistoryFailed => '無法載入您的觀看紀錄';

  @override
  String get bookmark => '收藏';

  @override
  String get settingsFullScreenLine => '應用程式會填滿螢幕，播放器則使用電視版面，適合連接電視的電腦。';

  @override
  String get settingsGeneralLine => '語言、啟動畫面、觀看紀錄';

  @override
  String get settingsSystemDefault => '系統預設';

  @override
  String get settingsWatchHistoryOn => '用於「繼續觀看」';

  @override
  String get searchChipSiteCheck => '待驗證';

  @override
  String searchChipLabelSiteCheck(String provider) {
    return '$provider，正在等待真人驗證';
  }

  @override
  String get searchCheckStateChecking => '自動驗證中…';

  @override
  String get searchCheckStateOpening => '正在開啟驗證…';

  @override
  String get sourcesOpen => '開啟';

  @override
  String get sourcesPeerToPeer => 'P2P';

  @override
  String extensionFailedBlocked(String host) {
    return '$host 封鎖了此連線；請嘗試關閉 VPN';
  }

  @override
  String extensionFailedHttp(String host, String status) {
    return '$host 回應錯誤 $status';
  }

  @override
  String get extensionNotHandled => '不支援這類作品';

  @override
  String sourcesOfSystem(String system) {
    return '$system 來源';
  }

  @override
  String get sourcesAsking => '正在查詢附加元件…';

  @override
  String get sourcesSearchingLinks => '正在搜尋來源…';

  @override
  String sourcesFromAddons(int links, int addons) {
    String _temp0 = intl.Intl.pluralLogic(
      addons,
      locale: localeName,
      other: '$addons 個附加元件',
    );
    String _temp1 = intl.Intl.pluralLogic(
      links,
      locale: localeName,
      other: '$links 個來源',
    );
    return '$_temp0提供 $_temp1';
  }

  @override
  String sourcesFound(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '找到 $count 個來源',
    );
    return '$_temp0';
  }

  @override
  String sourcesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 個來源',
    );
    return '$_temp0';
  }

  @override
  String sourcesCountUnavailable(int count, int unavailable) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 個來源',
    );
    return '$_temp0，$unavailable 個無法使用';
  }

  @override
  String sourcesWorking(int count) {
    return '$count 個可用';
  }

  @override
  String sourcesWorkingUnavailable(int working, int unavailable) {
    return '$working 個可用，$unavailable 個無法使用';
  }

  @override
  String sourcesUnavailable(int count) {
    return '$count 個無法使用';
  }

  @override
  String get sourcesTopPick => '首選';

  @override
  String sourcesReady(int count) {
    return '可立即播放（$count）';
  }

  @override
  String get sourcesTested => '已測試';

  @override
  String get sourcesDirect => '直接連結';

  @override
  String get sourcesNoneForTitle => '沒有此作品的來源';

  @override
  String get sourcesWaiting => '等待中…';

  @override
  String sourcesBlocked(int status) {
    return '遭封鎖（$status）';
  }

  @override
  String sourcesNotFound(int status) {
    return '找不到（$status）';
  }

  @override
  String get sourcesUnreachable => '無法連線';

  @override
  String get sourcesTimedOut => '逾時';

  @override
  String get sourcesClearFilters => '清除篩選條件';

  @override
  String get sourcesEmptyNoneOn => '目前沒有啟用任何能尋找來源的附加元件或抓取器。請到「擴充功能」新增。';

  @override
  String get sourcesEmptyNoId => '此作品沒有 TMDB 或 IMDb ID，因此找不到來源';

  @override
  String get sourcesEmptyNotHandledAddons => '您的附加元件都沒有這類作品的來源。';

  @override
  String get sourcesEmptyNotHandledScrapers => '您的抓取器都沒有這類作品的來源。';

  @override
  String get sourcesEmptyNotHandledBoth => '您的附加元件和抓取器都沒有這類作品的來源。';

  @override
  String get sourcesEmptyNothingFoundAddons => '沒有附加元件找到此作品的來源。';

  @override
  String get sourcesEmptyNothingFoundBoth => '沒有附加元件或抓取器找到此作品的來源。';

  @override
  String get sourcesEmptyAllFailedAddons => '所有附加元件都失敗了。請檢查網路連線或更新附加元件。';

  @override
  String get sourcesEmptyAllFailedBoth => '所有附加元件和抓取器都失敗了。請檢查網路連線或更新擴充功能。';

  @override
  String sourcesEmptySomeFailedAddons(int failed, int total) {
    return '找不到來源。$total 個附加元件中有 $failed 個失敗。';
  }

  @override
  String sourcesEmptySomeFailedBoth(int failed, int total) {
    return '找不到來源。$total 個附加元件和抓取器中有 $failed 個失敗。';
  }

  @override
  String get bookmarkRemoved => '已取消收藏';

  @override
  String get libraryUndo => '復原';

  @override
  String get libraryCantOpen => '無法從這裡開啟此作品。';

  @override
  String get libraryRemoveFailed => '無法移除，請重試。';

  @override
  String get libraryStillLoading => '擴充功能仍在載入，請稍後再試。';

  @override
  String get historyTitle => '觀看紀錄';

  @override
  String get historyOff => '觀看紀錄已關閉，因此不會新增任何內容。';

  @override
  String get libraryDownloadQueue => '下載佇列';

  @override
  String get libraryInProgress => '進行中';

  @override
  String libraryCountDownloading(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString 項下載中';
  }

  @override
  String libraryCountQueued(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString 項排隊中';
  }

  @override
  String libraryCountWaiting(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString 項等待中';
  }

  @override
  String libraryCountPaused(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString 項已暫停';
  }

  @override
  String libraryCountFailed(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString 項失敗';
  }

  @override
  String libraryCountDone(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString 項已完成';
  }

  @override
  String get libraryStatusQueued => '排隊中';

  @override
  String get libraryStatusStarting => '啟動中';

  @override
  String get libraryStatusWaiting => '等待中';

  @override
  String get libraryReasonNoSpace => '儲存空間不足';

  @override
  String get libraryReasonConnection => '連線已中斷';

  @override
  String get libraryReasonNoAccess => '沒有資料夾的存取權限';

  @override
  String get libraryReasonLink => '連結已失效';

  @override
  String get libraryReasonNoLink => '找不到來源';

  @override
  String get libraryFindsLink => '正在尋找新的連結';

  @override
  String get libraryReasonUnsupported => '這類內容無法下載';

  @override
  String get libraryFileGone => '找不到檔案。檔案已被移動或刪除。';

  @override
  String get libraryFileOutOfReach => '無法存取檔案所在的資料夾。記憶卡或磁碟機是否已連接？';

  @override
  String libraryEpisodeNamed(String number, String name) {
    return '$number：$name';
  }

  @override
  String get libraryShowEpisodes => '顯示集數';

  @override
  String get libraryHideEpisodes => '隱藏集數';

  @override
  String libraryArrived(String received, String total) {
    return '$received / $total';
  }

  @override
  String libraryArrivedAbout(String received, String total) {
    return '$received / 約 $total';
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
    return '約 $size';
  }

  @override
  String get settingsGroupPreferences => '偏好設定';

  @override
  String get settingsGroupApp => '應用程式';

  @override
  String get settingsSkystreamLine => '儲存庫及其擴充功能';

  @override
  String get settingsNuvioLine => '尋找來源的抓取器';

  @override
  String get settingsStremioLine => '目錄、來源與字幕';

  @override
  String get settingsAppLine => '開發者選項';

  @override
  String get settingsAboutLine => '開發者、社群、版本';

  @override
  String get settingsNotSaved => '無法儲存此變更，只會保留到您關閉應用程式為止。';

  @override
  String get settingsSkystream => 'SkyStream 供應商';

  @override
  String get settingsApp => '應用程式資料與開發者';

  @override
  String sourceNumber(int number) {
    return '來源 $number';
  }

  @override
  String get librarySelect => '選取';

  @override
  String librarySelectedCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '已選取 $countString 項';
  }

  @override
  String librarySelectedOf(int selected, int count) {
    final intl.NumberFormat selectedNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String selectedString = selectedNumberFormat.format(selected);
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '共 $countString 項，已選取 $selectedString 項';
  }

  @override
  String get librarySelectAll => '全選';

  @override
  String get libraryDeselectAll => '取消全選';

  @override
  String get libraryCancelSelection => '結束選取';

  @override
  String get librarySelectDone => '完成';

  @override
  String get libraryDeleteSelected => '刪除所選項目';

  @override
  String libraryDeleteCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '刪除 $countString 項';
  }

  @override
  String get libraryDeleteOne => '刪除這項下載？';

  @override
  String libraryDeleteEpisodes(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '刪除 $countString 集？',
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
      other: '刪除 $countString 項下載？',
    );
    return '$_temp0';
  }

  @override
  String libraryDeleteOneBody(String name) {
    return '將從這台裝置上刪除「$name」。';
  }

  @override
  String libraryDeleteManyBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '這些檔案將從這台裝置上刪除。',
      one: '這個檔案將從這台裝置上刪除。',
    );
    return '$_temp0';
  }

  @override
  String libraryDeleteFrees(String size) {
    return '這樣可以釋放 $size。';
  }

  @override
  String libraryDeletePartBody(String name) {
    return '將刪除「$name」已下載的部分。';
  }

  @override
  String libraryDeletePartsBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '將刪除這些下載中已收到的部分。',
      one: '將刪除這項下載中已收到的部分。',
    );
    return '$_temp0';
  }

  @override
  String get libraryRemoveQuestion => '從清單中移除？';

  @override
  String libraryRemoveGone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '檔案已不存在。',
    );
    return '$_temp0';
  }

  @override
  String libraryRemoveOutOfReach(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '目前無法存取檔案，因此檔案會留在原處。',
    );
    return '$_temp0';
  }

  @override
  String libraryRefusedOne(String name) {
    return '無法刪除「$name」';
  }

  @override
  String libraryRefusedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '無法刪除 $count 項下載',
    );
    return '$_temp0';
  }

  @override
  String libraryRefusedBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '檔案會留在原處。只從清單中移除嗎？',
    );
    return '$_temp0';
  }

  @override
  String get libraryKeep => '保留';

  @override
  String libraryStayOutOfReach(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 項下載仍留在清單中。目前無法存取檔案所在的資料夾。',
    );
    return '$_temp0';
  }

  @override
  String libraryStayRefused(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 項下載無法刪除，仍留在清單中。',
    );
    return '$_temp0';
  }

  @override
  String get libraryRemoveLater => '目前還無法移除，請稍後再試。';

  @override
  String get libraryDeleted => '已刪除';

  @override
  String get libraryCancelDownload => '中止下載';

  @override
  String get libraryCancelQuestion => '中止這項下載？';

  @override
  String libraryCancelBody(String size) {
    return '已下載的 $size 將被刪除。';
  }

  @override
  String get libraryDownloadFailed => '下載失敗';

  @override
  String libraryStartFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '無法開始 $count 項下載，請重試。',
    );
    return '$_temp0';
  }

  @override
  String get libraryQueuedHint => '其他下載完成後就會開始。';

  @override
  String get libraryWaits => '會自動繼續。';

  @override
  String get libraryWaitsNetwork => '沒有網路連線。恢復連線後會自動繼續。';

  @override
  String get libraryWaitsBusy => '網站忙碌中。稍後會自動繼續。';

  @override
  String get libraryOnlyWhileOpen => '只有在 SkyStream 開啟時才會下載。';

  @override
  String get libraryReasonTooLarge => '此磁碟機無法存放超過 4 GB 的檔案';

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
    return '$hours 小時 $minutes 分鐘';
  }

  @override
  String libraryTimeMinutes(String minutes) {
    return '$minutes 分鐘';
  }

  @override
  String get libraryTimeSoon => '不到 1 分鐘';

  @override
  String get libraryPauseAll => '全部暫停';

  @override
  String get libraryResumeAll => '全部繼續';

  @override
  String get libraryDownloadAgain => '重新下載';

  @override
  String get libraryWaitingNetwork => '沒有網路連線';

  @override
  String get libraryWaitingBusy => '網站忙碌中';

  @override
  String libraryTimeLeft(String time) {
    return '剩餘：$time';
  }

  @override
  String get playerReasonUnsupported => '這台裝置無法播放這類來源';

  @override
  String get homePreviousSlide => '上一部作品';

  @override
  String get homeNextSlide => '下一部作品';

  @override
  String get bookmarkAdded => '已加入收藏';

  @override
  String syncedRemoved(String title) {
    return '已從 Trakt 移除「$title」';
  }

  @override
  String get exploreSource => '「探索」的內容來源';

  @override
  String get exploreSourceMovies => '電影與影集';

  @override
  String get exploreSourceMoviesFrom => '來自 TMDB 的電影與影集';

  @override
  String get exploreSourceAnimeFrom => '來自 AniList 的動漫';

  @override
  String exploreSourceNamed(String source) {
    return '「探索」的內容來源：$source';
  }

  @override
  String get exploreFilterOn => '已套用篩選';

  @override
  String get searchProvidersNone => '沒有符合的供應商';

  @override
  String get homeRefresh => '重新整理';

  @override
  String get exploreHeroFailed => '無法載入這些作品';

  @override
  String get exploreNothingMatches => '沒有符合篩選條件的作品';

  @override
  String get exploreNothingHere => '這裡目前沒有內容';

  @override
  String get settingsGroupAccounts => '帳戶與網路';

  @override
  String get settingsLinkElsewhere => '請在手機或電腦上開啟此網址';

  @override
  String get settingsLinkNotOpened => '無法開啟此網址';

  @override
  String libraryEpisodeVoice(String episode, String voice) {
    return '$episode（$voice）';
  }

  @override
  String titleEpisodeNumber(int number) {
    return '第 $number 集';
  }

  @override
  String get titleEpisodeNoName => '單集';

  @override
  String titleEpisodesInRange(String range) {
    return '第 $range 集';
  }

  @override
  String titleSpokenRating(String score) {
    return '評分 $score';
  }

  @override
  String titleSpokenMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 分鐘',
    );
    return '$_temp0';
  }

  @override
  String titleSpokenMinutesLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '剩餘 $count 分鐘',
    );
    return '$_temp0';
  }

  @override
  String titlePlayerNotInstalled(String player) {
    return '這台裝置未安裝 $player，因此改由內建播放器播放。';
  }

  @override
  String titlePlayerFailed(String player) {
    return '$player 無法開啟此內容，因此改由內建播放器播放。';
  }

  @override
  String titlePlayerMayFail(String player) {
    return '$player 可能無法播放此來源。';
  }

  @override
  String get sourcesRefresh => '重新整理';

  @override
  String get sourcesDetails => '詳情';

  @override
  String get sourcesDetailsHide => '隱藏';

  @override
  String sourcesStatusAddons(int count) {
    return '附加元件狀態 · $count';
  }

  @override
  String sourcesStatusScrapers(int count) {
    return 'Nuvio 抓取器 · $count';
  }

  @override
  String sourcesStatusBoth(int count) {
    return '附加元件與抓取器 · $count';
  }

  @override
  String sourcesTriedIds(String ids) {
    return '已嘗試的 ID：$ids';
  }

  @override
  String get sourcesCopy => '複製';

  @override
  String get sourcesCopied => '已複製診斷資訊';

  @override
  String get sourcesWhy => '為什麼？';

  @override
  String get sourcesNoLink => '此來源沒有可用的連結。';

  @override
  String sourcesOpenFailed(String name) {
    return '無法開啟 $name。';
  }

  @override
  String get seasonSpecials => '特別篇';

  @override
  String get libraryNoticeRunning => '下載中';

  @override
  String get libraryNoticeFinished => '已下載';

  @override
  String get libraryNoticeStopped => '已停止。開啟 SkyStream 即可繼續。';

  @override
  String playerNameAndState(String name, String state) {
    return '$name：$state';
  }

  @override
  String get watchParty => '觀影派對';

  @override
  String get partyStart => '發起觀影派對';

  @override
  String get partyAbout => '每個人都用自己的擴充功能播放，大家的進度和暫停會保持同步，還能一起聊天。';

  @override
  String get partyCode => '邀請碼';

  @override
  String get partyShare => '分享';

  @override
  String partyInvitation(String title, String code) {
    return '來 SkyStream 跟我一起看 $title 吧。開啟「設定」，選擇「使用邀請碼加入」，然後輸入 $code。';
  }

  @override
  String get partyHere => '目前成員';

  @override
  String get partyInvite => '邀請';

  @override
  String get partyChat => '聊天';

  @override
  String partyYou(String name) {
    return '$name（您）';
  }

  @override
  String get partyGuest => '訪客';

  @override
  String get partyHost => '主辦人';

  @override
  String get partyReady => '準備好了';

  @override
  String get partyLooking => '正在尋找來源';

  @override
  String get partyNoSource => '找不到來源';

  @override
  String get partyAway => '暫時離開';

  @override
  String get partyTogether => '一起開始';

  @override
  String get partyHostStarts => '影片會由主辦人開始播放。';

  @override
  String get partyComeBack => '回到影片';

  @override
  String get partyMissing => '您的擴充功能都找不到這部影片。請自行選擇來源，之後就會和其他人同步播放。';

  @override
  String get partyByHand => '選擇來源後，就會和其他人同步播放。';

  @override
  String get partyEveryone => '所有人都能暫停';

  @override
  String get partyLeave => '離開觀影派對';

  @override
  String get partyName => '您的名字';

  @override
  String get partyJoin => '使用邀請碼加入';

  @override
  String get partyJoinLine => '加入別人發起的觀影派對，一起觀看';

  @override
  String get partyJoinNow => '加入';

  @override
  String get partyCodeWrong => '邀請碼由 8 位英文字母和數字組成。';

  @override
  String get partyConnecting => '正在連線…';

  @override
  String get partyAgain => '正在重新連線…';

  @override
  String get partyNotThere => '找不到使用此邀請碼的觀影派對，可能已經結束。';

  @override
  String get partyFull => '此觀影派對人數已滿。';

  @override
  String get partyTooMany => '嘗試次數過多。請在 1 小時後再試。';

  @override
  String get partyClosed => '觀影派對目前無法使用。請稍後再試。';

  @override
  String get partyOffline => '無法連線至觀影派對。請檢查網路連線。';

  @override
  String get partyOver => '觀影派對已結束。';

  @override
  String get partyMessage => '訊息';

  @override
  String get partySend => '傳送';

  @override
  String get partyNoMessages => '還沒有訊息';

  @override
  String partyPaused(String name) {
    return '$name 為所有人暫停了播放';
  }

  @override
  String get partyYouPaused => '您為所有人暫停了播放';

  @override
  String partyWaitingFor(String name) {
    return '正在等待 $name';
  }

  @override
  String partyWaitingForMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '正在等待 $count 人',
    );
    return '$_temp0';
  }

  @override
  String partyPeople(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '目前有 $count 位成員',
    );
    return '$_temp0';
  }

  @override
  String get partyOnlyHostPauses => '只有主辦人可以暫停';

  @override
  String get partyOnlyHostJumps => '只有主辦人可以快轉或倒轉';

  @override
  String get partyOnlyHostPicks => '只有主辦人可以選擇播放內容';

  @override
  String get partyGoesOn => '您仍在觀影派對中。';

  @override
  String partySwitch(String title) {
    return '改看 $title';
  }

  @override
  String get partyNoSwitch => '目前無法選擇其他影片。';

  @override
  String playerOptionsSubtitles(String track) {
    return '選項，字幕：$track';
  }

  @override
  String get playerSeekBar => '進度列';

  @override
  String playerSpokenHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 小時',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 分鐘',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 秒',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenPlace(String time, String length) {
    return '$time，全長 $length';
  }

  @override
  String get playerShowControls => '顯示控制項';

  @override
  String get playerNextEpisode => '下一集';

  @override
  String playerNextEpisodeIn(int count) {
    return '$count 秒後播放下一集';
  }

  @override
  String playerNextStartsAfter(int count) {
    return '$count 秒後自動播放';
  }

  @override
  String playerNextSkips(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '將略過 $count 集動畫原創內容',
    );
    return '$_temp0';
  }

  @override
  String get settingsNotSavedUndone => '無法儲存此變更。';

  @override
  String get settingsPlayerLine => '手勢、播放、畫質、按鈕';

  @override
  String get settingsPlayerGestures => '觸控手勢';

  @override
  String get settingsPlayerPlayback => '播放';

  @override
  String get settingsPlayerControls => '控制項';

  @override
  String get settingsMaximumVolume => '最大音量';

  @override
  String settingsVolumeLouder(int percent) {
    return '$percent% · 比原始音量更大聲';
  }

  @override
  String settingsVolumeNoBoost(int percent) {
    return '$percent% · 不增強';
  }

  @override
  String get settingsMaximumVolumeHelp =>
      '超過 100% 時，播放器會將聲音放大到超過錄製時的音量。小聲的影片會變大聲，大聲的影片則可能失真。';

  @override
  String get settingsQualityFilter => '畫質篩選模式';

  @override
  String get settingsQualityFilterAll => '顯示全部（僅排序）';

  @override
  String get settingsQualityFilterAllLine => '來源會依您的畫質偏好排序，但不會隱藏任何來源。';

  @override
  String get settingsQualityFilterHideBelow => '隱藏低於偏好的來源';

  @override
  String get settingsQualityFilterHideBelowLine =>
      '只顯示等於或高於偏好畫質的來源。如果沒有符合的來源，則會顯示全部。';

  @override
  String get settingsQualityFilterHideAbove => '隱藏高於偏好的來源';

  @override
  String get settingsQualityFilterHideAboveLine =>
      '只顯示等於或低於偏好畫質的來源（節省流量模式）。如果沒有符合的來源，則會顯示全部。';

  @override
  String get settingsQualityFilterNote => '此篩選以畫質偏好（Wi-Fi / 行動網路）所設定的畫質為基準。';

  @override
  String get settingsSubtitlesLine => '預設值、大小、顏色、位置';

  @override
  String get settingsSubtitlesAppearance => '外觀';

  @override
  String get settingsSubtitlesPreview => '字幕預覽';

  @override
  String get settingsNetworkLine => 'DNS over HTTPS、GitHub 代理';

  @override
  String get settingsDnsLine => '透過加密連線查詢網站位址，適用於整個應用程式及其擴充功能。';

  @override
  String settingsDnsSilent(String service) {
    return '$service · 沒有回應，因此改用裝置的 DNS';
  }

  @override
  String get settingsDnsAddressNeeded => '請輸入以 https:// 開頭的網址';

  @override
  String settingsDnsNoAnswer(String host) {
    return '$host 沒有回應。';
  }

  @override
  String settingsDnsNotDns(String host) {
    return '$host 有回應，但不是 DNS over HTTPS 伺服器。';
  }

  @override
  String settingsDnsRefused(String host) {
    return '$host 拒絕回應此應用程式。';
  }

  @override
  String settingsDnsBlocksAds(String host) {
    return '$host · 封鎖廣告';
  }

  @override
  String get settingsSaveAnyway => '仍要儲存';

  @override
  String get libraryFolder => '下載位置';

  @override
  String get libraryFolderUsual => '這台裝置的「下載」資料夾';

  @override
  String get libraryFolderOther => '其他資料夾';

  @override
  String get libraryFolderOtherHint => '位於記憶卡、磁碟機或其他位置';

  @override
  String get libraryFolderNote => '影片會存放在該處名為 Skystream 的資料夾中。已下載的內容會留在原處。';

  @override
  String get libraryFolderTrying => '正在檢查應用程式能否儲存到該處…';

  @override
  String get libraryFolderFull => '該資料夾已沒有可用空間。';

  @override
  String get libraryFolderNotAllowed => '應用程式沒有儲存到該處的權限。您可以在裝置的設定中變更。';

  @override
  String get libraryFolderUnwritable => '應用程式無法儲存到該資料夾，請選擇其他資料夾。';

  @override
  String get libraryFolderGone => '無法存取該資料夾。磁碟機或記憶卡是否仍已連接？';

  @override
  String get libraryFolderNoWindow => '這台裝置無法選擇資料夾。';

  @override
  String get libraryParallel => '同時下載數量';

  @override
  String libraryParallelCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '一次 $count 項',
    );
    return '$_temp0';
  }

  @override
  String get libraryConnections => '每項下載的連線數';

  @override
  String libraryConnectionsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 個連線',
    );
    return '$_temp0';
  }

  @override
  String get libraryConnectionsNote => '連線越多，速度可能越快。有些網站只允許一個連線。';

  @override
  String get searchMoviesAndShows => '電影與影集';

  @override
  String searchIn(String what) {
    return '搜尋範圍：$what';
  }

  @override
  String searchStatusProviders(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 個供應商',
    );
    return '$_temp0';
  }

  @override
  String searchStatusAnswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 個已回應',
    );
    return '$_temp0';
  }

  @override
  String searchStatusAllAnswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '全部已回應',
      one: '已回應',
    );
    return '$_temp0';
  }

  @override
  String searchStatusFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 個失敗',
    );
    return '$_temp0';
  }

  @override
  String searchStatusSiteChecks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 個待驗證',
    );
    return '$_temp0';
  }

  @override
  String get searchOneSearching => '搜尋中…';

  @override
  String get searchOneSiteCheck => '正在等待真人驗證';

  @override
  String searchOneSoFar(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 個結果',
    );
    return '目前有 $_temp0';
  }

  @override
  String get gridAddonGone => '此附加元件已停用或已解除安裝';

  @override
  String get gridManageAddons => '管理附加元件';

  @override
  String get exploreSourceStremioFrom => '來自您附加元件的目錄';

  @override
  String get exploreStremio => '探索 Stremio';

  @override
  String exploreAddonCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 個附加元件',
    );
    return '$_temp0';
  }

  @override
  String exploreCatalogCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 個目錄',
    );
    return '$_temp0';
  }

  @override
  String get exploreNoStreams => '您的附加元件都還沒有來源。請安裝有來源的附加元件，才能播放內容。';

  @override
  String get exploreNoAddons => '尚無附加元件';

  @override
  String get exploreNoAddonsHint => '請先安裝 Cinemeta 取得目錄，再安裝一個有來源的附加元件。';

  @override
  String get exploreNoCatalogs => '沒有可瀏覽的目錄';

  @override
  String get exploreNoCatalogsHint => '您的附加元件都沒有目錄。Cinemeta 有。';

  @override
  String get exploreCatalogsEmpty => '您的目錄目前沒有內容';

  @override
  String get exploreSearchNone => '找不到結果';

  @override
  String get exploreSearchNoneHint => '請嘗試其他片名，或檢查有沒有錯字。';

  @override
  String homeCheckRunning(String site) {
    return '正在自動處理 $site 的真人驗證…';
  }

  @override
  String get playerPlaysFromStartOnly => '此來源無法快轉或倒轉，只能從頭播放。';

  @override
  String get playerMinuteMissing => '此影片缺少約 1 分鐘的內容。';

  @override
  String get playerSubtitlesNotLoaded => '無法載入這個字幕。';

  @override
  String get playerAudioNotPlayable => '無法播放該音軌。';

  @override
  String get playerReasonUndecodable => '這台裝置無法播放此影片格式';

  @override
  String get settingsDefaultPlayerNote => '您必須先安裝其他播放器。在其他播放器中觀看的內容不會加入觀看紀錄。';

  @override
  String get settingsLinkQrCode => '此網址的 QR Code';

  @override
  String get accountSubtitleServices => '字幕服務';

  @override
  String get accountBuiltIn => '內建，不需帳戶';

  @override
  String get accountOwnKey => '您自己的 API 金鑰';

  @override
  String get accountKeySaved => '已儲存 API 金鑰';

  @override
  String get accountNotSet => '尚未設定';

  @override
  String accountSignedInAs(String name) {
    return '已登入：$name';
  }

  @override
  String accountSetUp(String service) {
    return '$service 已設定完成。';
  }

  @override
  String get accountKeyOptional => 'API 金鑰（選填）';

  @override
  String get accountKeyNeeded => '請輸入您的 API 金鑰。';

  @override
  String get accountBothOrNeither => '使用者名稱與密碼請都填寫，或都留空。';

  @override
  String get accountShowPassword => '顯示密碼';

  @override
  String get accountCreate => '建立帳戶';

  @override
  String get accountGetKey => '取得金鑰';

  @override
  String get accountSubDlFetch => '或登入以自動取得金鑰。您的密碼不會被保留。';

  @override
  String accountKeyUnknown(String service) {
    return '$service 無法辨識此金鑰。請從您的帳戶重新複製。';
  }

  @override
  String accountSignInRefused(String service) {
    return '$service 不接受此使用者名稱或密碼。';
  }

  @override
  String accountWithoutKey(String service) {
    return '此 $service 帳戶還沒有金鑰。請在其網站上建立一個。';
  }

  @override
  String accountNoAnswer(String service) {
    return '無法連線至 $service。請檢查網路連線。';
  }

  @override
  String accountPause(String service) {
    return '$service 要求暫停一下，請稍後再試。';
  }

  @override
  String accountPauseMinutes(String service, int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: '$service 要求暫停一下，請在 $minutes 分鐘後再試。',
    );
    return '$_temp0';
  }

  @override
  String accountBlocked(String service) {
    return '$service 回傳了網頁而不是資料，可能遭到您的網路或真人驗證阻擋。請嘗試其他網路。';
  }

  @override
  String accountBlockedTryDns(String service) {
    return '$service 回傳了網頁而不是資料，可能遭到您的網路或真人驗證阻擋。請嘗試其他網路，或在「設定 › 網路」中開啟 DNS over HTTPS。';
  }

  @override
  String accountUnreadable(String service) {
    return 'SkyStream 看不懂 $service 的回應。';
  }

  @override
  String get accountUnprotected =>
      '這台電腦的安全保管區無法存放 SkyStream 的登入資訊。這些資訊會存放在應用程式自己的設定檔中，其他程式可以讀取。';

  @override
  String get settingsIntegrations => '整合服務與中繼資料';

  @override
  String get settingsIntegrationsLine => 'TMDB 金鑰、略過按鈕';

  @override
  String get settingsMetadata => '中繼資料';

  @override
  String get settingsSkipping => '略過按鈕';

  @override
  String get settingsAnimeSkip => 'AnimeSkip';

  @override
  String get settingsAnimeSkipLine => '尋找動漫的片頭與片尾 · 測試版';

  @override
  String get settingsIntroDb => 'IntroDB';

  @override
  String get settingsIntroDbLine => '尋找影集的片頭 · 測試版';

  @override
  String get accountTmdbKey => 'TMDB API 金鑰';

  @override
  String get accountTmdbNuvio => '正在使用 Nuvio 的金鑰';

  @override
  String get accountTmdbMissing => '未設定。「探索」和海報需要金鑰。';

  @override
  String get accountTmdbHelp => '「探索」中的電影與影集、海報和劇情簡介都來自 TMDB。您可以免費取得自己的金鑰。';

  @override
  String get accountTmdbLongToken => '這是 TMDB 較長的存取權杖。請改為複製較短的 API 金鑰。';

  @override
  String get accountTmdbEnter => '輸入 TMDB 金鑰';

  @override
  String get accountNuvioTmdbKey => '移除 Nuvio 的 TMDB 金鑰';

  @override
  String get accountNuvioTmdbKeyLine => '先前為 Nuvio 外掛程式儲存的金鑰';

  @override
  String get accountNuvioTmdbRemove => '移除 Nuvio 的 TMDB 金鑰？';

  @override
  String get accountNuvioTmdbRemoveBody => '之後 Nuvio 外掛程式會與應用程式的其他部分使用相同的金鑰。';

  @override
  String accountSignInEnded(String service) {
    return '您在 $service 的登入已失效。';
  }

  @override
  String get accountSignInAgain => '請到「設定 › 帳戶」重新登入。';

  @override
  String get accountTrakt => 'Trakt';

  @override
  String get accountSimkl => 'Simkl';

  @override
  String get accountMyAnimeList => 'MyAnimeList';

  @override
  String get accountAniList => 'AniList';

  @override
  String get accountTracking => '進度同步';

  @override
  String get accountSectionLine => '字幕、進度同步、Debrid 等';

  @override
  String get accountConnected => '已連結';

  @override
  String get accountNotConnected => '未連結';

  @override
  String get accountEnded => '此登入已失效，請重新登入。';

  @override
  String get accountStuck => 'SkyStream 無法讀取此登入資訊。請重試，或重新登入。';

  @override
  String get accountStuckKeyring => 'SkyStream 無法讀取此登入資訊。請解鎖您的鑰匙圈，或重新登入。';

  @override
  String accountConnect(String service) {
    return '連結 $service';
  }

  @override
  String accountCodeHelpOpen(String service) {
    return '請開啟 $service 的頁面並授權 SkyStream。代碼會自動填入。';
  }

  @override
  String get accountCodeHelpScan => '或用手機掃描 QR Code。';

  @override
  String get accountCodeHelpTv =>
      '請用手機掃描 QR Code，或在任何裝置上前往該網址並輸入代碼，然後授權 SkyStream。';

  @override
  String accountCodeOpen(String site) {
    return '開啟 $site';
  }

  @override
  String get accountCodeCopy => '複製代碼';

  @override
  String get accountCodeAsking => '正在取得代碼…';

  @override
  String accountCodeWaiting(String service) {
    return '正在等待 $service…';
  }

  @override
  String accountCodeTrying(String service) {
    return '無法連線至 $service，重試中…';
  }

  @override
  String accountCodeNoBrowser(String address) {
    return '無法開啟瀏覽器。請在任何裝置上前往 $address 並輸入代碼。';
  }

  @override
  String get accountCodeExpired => '代碼已過期。';

  @override
  String get accountCodeNew => '取得新代碼';

  @override
  String accountDeclined(String service) {
    return '您在 $service 拒絕了授權。';
  }

  @override
  String accountReadOnly(String service) {
    return '$service 只給予讀取權限，因此無法傳送任何內容。請一併允許 SkyStream 寫入。';
  }

  @override
  String accountWrongApp(String service) {
    return '$service 不接受此版本的 SkyStream。更新或許能解決問題。';
  }

  @override
  String get accountNotKept => '這台裝置無法儲存登入資訊，因此連結沒有成功。';

  @override
  String get accountNoOwnBrowser => '無法啟動 SkyStream 內建的瀏覽器。';

  @override
  String get accountNoOwnBrowserWindows =>
      '無法啟動 SkyStream 內建的瀏覽器。在 Windows 10 上需要 Microsoft 的 WebView2 Runtime。';

  @override
  String accountNotConnectedTitle(String service) {
    return '無法連結 $service';
  }

  @override
  String accountIsConnected(String service) {
    return '已連結 $service。';
  }

  @override
  String get accountDisconnect => '取消連結';

  @override
  String accountDisconnectAsk(String service) {
    return '取消連結 $service？';
  }

  @override
  String accountDisconnectBody(String service) {
    return '您的觀看紀錄會保留在 $service 上。';
  }

  @override
  String accountDisconnectWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '有 $count 筆觀看紀錄尚未傳送，將會遺失。',
    );
    return '$_temp0';
  }

  @override
  String accountEndedTitle(String service) {
    return '您的 $service 登入已失效';
  }

  @override
  String accountStuckTitle(String service) {
    return 'SkyStream 無法讀取您的 $service 登入資訊';
  }

  @override
  String accountRenewBody(String service) {
    return '重新登入即可繼續同步觀看紀錄。如果取消連結，已同步的觀看紀錄會保留在 $service 上。';
  }

  @override
  String accountRenewWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '有 $count 筆觀看紀錄尚未傳送，取消連結後將會遺失。',
    );
    return '$_temp0';
  }

  @override
  String get accountRenew => '重新登入';

  @override
  String get playerTooHeavy => '此影片對這台裝置的負擔太重。';

  @override
  String playerTooHeavyLighter(String options, String tab) {
    return '此影片對這台裝置的負擔太重。較輕的選擇：$options › $tab';
  }

  @override
  String get playerReasonNotSafe => '連線不安全，請檢查裝置的日期和時間';

  @override
  String get playerReasonLinkGone => '連結已失效';

  @override
  String get playerPanelSourceSoftware => '以軟體解碼';

  @override
  String get playerPanelSourceChecked => '已通過真人驗證';

  @override
  String get playerPanelAudioUnread => '無法讀取音軌';

  @override
  String get playerPanelAudioDelayKept => '已記住此作品的設定';

  @override
  String get playerPanelTrackForced => '強制';

  @override
  String get playerPanelTrackSdh => 'SDH';

  @override
  String get playerPanelTrackCommentary => '幕後講評';

  @override
  String get playerPanelSubtitleFailed => '無法載入 · 重試';

  @override
  String get playerPanelSubtitleUnread => '無法讀取字幕';

  @override
  String get playerPanelSubtitleNoEpisode => '檔案中沒有這一集';

  @override
  String get playerPanelSubtitleNoPicker => '這台裝置沒有可用來選擇檔案的應用程式';

  @override
  String get playerPanelSubtitleSecond => '第二字幕';

  @override
  String get playerSearchAllLanguages => '所有語言';

  @override
  String get playerStyleStyled => '特效字幕';

  @override
  String get playerStyleAsMade => '原始樣式';

  @override
  String get playerStyleMine => '我的樣式';

  @override
  String get playerStatsEngine => '播放引擎';

  @override
  String get playerStatsPicture => '畫面';

  @override
  String get playerStatsVideo => '視訊';

  @override
  String get playerStatsHardware => '硬體';

  @override
  String get playerStatsSoftware => '軟體';

  @override
  String get playerStatsBuffer => '緩衝';

  @override
  String get playerStatsDropped => '掉格';

  @override
  String get playerStatsRow => '播放統計';

  @override
  String get playerStatsRowLine => '在影片上顯示解碼器、位元率、緩衝和掉格';

  @override
  String get playerSeekPicturesRow => '進度列預覽畫面';

  @override
  String get playerSubtitleLanguageAuto => '使用應用程式的語言；影片沒有該語言時使用英語';

  @override
  String playerStartupTrying(String source) {
    return '正在嘗試 $source';
  }

  @override
  String get playerStartupChecking => '正在檢查來源…';

  @override
  String get playerStartupHeld => '請選擇來源';

  @override
  String get playerStartupChooseFile => '請選擇檔案';

  @override
  String playerStartupFiles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 個檔案',
    );
    return '$_temp0';
  }

  @override
  String get playerStartupTryAgain => '重試';

  @override
  String get playerStartupElsewhere => '用其他播放器開啟';

  @override
  String playerStartupElsewhereIn(String player) {
    return '用 $player 開啟';
  }

  @override
  String playerStartupElsewhereLost(String player, String headers) {
    return '$player 無法傳送此來源可能需要的 $headers。';
  }

  @override
  String playerStartupElsewhereOver(String player) {
    return '$player 會從頭開始播放。';
  }

  @override
  String playerStartupElsewhereMissing(String player) {
    return '這台裝置上沒有 $player。';
  }

  @override
  String playerStartupElsewhereFailed(String player) {
    return '$player 沒有開啟連結。';
  }

  @override
  String get nuvioSearchForStreams => '搜尋來源';

  @override
  String get stremioSearchAddons => '查詢 Stremio 附加元件';

  @override
  String sourcesDebridSending(String service) {
    return '正在將磁力連結傳送至 $service…';
  }

  @override
  String get sourcesDebridReading => '正在讀取種子內容…';

  @override
  String sourcesDebridPreparing(String service) {
    return '$service：準備中…';
  }

  @override
  String sourcesDebridFetching(String service, int percent) {
    return '$service：下載中 $percent%';
  }

  @override
  String get sourcesDebridUnlocking => '正在取得直接連結…';

  @override
  String get titleForgetFailed => '無法從觀看紀錄中移除此作品';

  @override
  String get titleStillLoading => '仍在載入，此作品花的時間比平常久。';

  @override
  String get titleOpening => '開啟中…';

  @override
  String get titleBookmarked => '已收藏';

  @override
  String get titleNameCopied => '已複製到剪貼簿';

  @override
  String titleRuntimeShort(int count) {
    return '$count 分鐘';
  }

  @override
  String titleRuntimeHours(int hours) {
    return '$hours 小時';
  }

  @override
  String titleRuntimeLong(int hours, int minutes) {
    return '$hours 小時 $minutes 分鐘';
  }

  @override
  String titleEpisodeOfSeason(int number, int season) {
    return '第 $season 季第 $number 集';
  }

  @override
  String get titleNextEpisode => '下一集';

  @override
  String titleAirsIn(String episode) {
    return '距離$episode播出還有';
  }

  @override
  String get titleAiringNow => '現正播出';

  @override
  String titleDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days 天',
    );
    return '$_temp0';
  }

  @override
  String titleHours(int hours) {
    return '$hours 小時';
  }

  @override
  String get titleSortAscending => '集數排序：由小到大';

  @override
  String get titleSortDescending => '集數排序：由大到小';

  @override
  String titleSpokenRange(int from, int to) {
    return '第 $from 到 $to 集';
  }

  @override
  String titleChangeRange(String episodes) {
    return '$episodes，變更範圍';
  }

  @override
  String titlePlaySpecial(String label, int episode) {
    return '$label特別篇 $episode';
  }

  @override
  String titleSpecialNumber(int episode) {
    return '特別篇 $episode';
  }

  @override
  String get titleMarkWatched => '標示為已觀看';

  @override
  String get titleMarkUnwatched => '標示為未觀看';

  @override
  String get titleMarkUpTo => '將這集及之前標示為已觀看';

  @override
  String titleMarkedWatched(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已將 $countString 集標示為已觀看',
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
      other: '已將 $countString 集標示為未觀看',
    );
    return '$_temp0';
  }

  @override
  String titleUndoMarks(String what) {
    return '復原：$what';
  }

  @override
  String titleUndoIsAbove(String what) {
    return '$what。「復原」按鈕在集數上方。';
  }

  @override
  String get titleMarksUndone => '已復原';

  @override
  String get titleUndoFailed => '無法復原，請重試。';

  @override
  String titleMarkNoSeason(String season) {
    return '無法載入「$season」，觀看狀態沒有變更。';
  }

  @override
  String get titleMarksNotSaved => '無法儲存，觀看狀態沒有變更。';

  @override
  String titleLoadingSeason(String season) {
    return '正在載入「$season」…';
  }

  @override
  String get titleSelectEpisodes => '選取多集';

  @override
  String get titleSelectThis => '選取';

  @override
  String titleSelectedCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '已選取 $countString 集';
  }

  @override
  String get titleSelectAll => '全選';

  @override
  String titleSelectWhole(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '全部 $countString 集';
  }

  @override
  String get titleSelectSeasons => '所有季';

  @override
  String get titleStopSelecting => '結束選取';

  @override
  String get titleUnwatched => '未觀看';

  @override
  String titleSelectNoSeason(String season) {
    return '無法載入「$season」，沒有再選取其他集數。';
  }

  @override
  String get titleFiller => '動畫原創';

  @override
  String get titleRecap => '總集篇';

  @override
  String get titleSkipFiller => '略過動畫原創集';

  @override
  String get titleSkipFillerLine => '動畫原創集和總集篇';

  @override
  String get titleCast => '演員';

  @override
  String titleCastVoice(String name) {
    return '配音：$name';
  }

  @override
  String get titleTrailers => '預告片與花絮';

  @override
  String get titleTrailer => '預告片';

  @override
  String titleTrailerNumber(int number) {
    return '預告片 $number';
  }

  @override
  String titleSourcesHaving(int having, int asked) {
    String _temp0 = intl.Intl.pluralLogic(
      asked,
      locale: localeName,
      other: '$asked 個供應商',
    );
    return '$_temp0中有 $having 個';
  }

  @override
  String titleSourcesSearched(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已搜尋 $count 個供應商',
    );
    return '$_temp0';
  }

  @override
  String titleSourcesUnanswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 個供應商沒有回應',
    );
    return '$_temp0';
  }

  @override
  String get titleSourcesSearching => '正在您的供應商中搜尋';

  @override
  String get titleMoreLikeThis => '類似作品';

  @override
  String get nuvioChooseEpisode => '選擇集數';

  @override
  String nuvioScraperCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 個抓取器',
    );
    return '$_temp0';
  }

  @override
  String stremioSearchAddonsForEpisode(int season, int episode) {
    return '查詢附加元件：S$season E$episode';
  }

  @override
  String stremioAddonCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 個附加元件',
    );
    return '$_temp0';
  }

  @override
  String sourcesCountNotSaved(int count, int others) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 個來源',
    );
    return '$_temp0，另有 $others 個無法下載';
  }

  @override
  String get titleTorrentsStay => '在這台裝置上，種子會由內建播放器播放。';

  @override
  String titleTorrentRefused(String player) {
    return '系統不允許 SkyStream 在 $player 播放時於背景執行，因此改由內建播放器開啟。';
  }

  @override
  String titleTorrentUnclear(String player) {
    return '此種子有多部影片，而 $player 無法詢問要播放哪一部，因此改由內建播放器開啟。';
  }

  @override
  String get sourcesByHand => '手動搜尋';

  @override
  String get sourcesByHandHelp => '輸入片名或 TMDB ID。只會重新查詢 Nuvio 抓取器。';

  @override
  String get sourcesByHandField => '片名或 TMDB ID';

  @override
  String get sourcesByHandNeedsKey => '沒有 TMDB 金鑰時只能使用 ID，例如 tmdb:603。';

  @override
  String get sourcesByHandImdbNeedsKey =>
      '使用 IMDb ID 需要 TMDB 金鑰。使用 TMDB ID 則不需要。';

  @override
  String get sourcesByHandIsFilm => '該網址是電影，但這是影集。';

  @override
  String get sourcesByHandIsSeries => '該網址是影集，但這是電影。';

  @override
  String get sourcesByHandFailed => '無法查詢 TMDB。仍然可以使用 ID。';

  @override
  String sourcesByHandId(String id) {
    return 'TMDB ID $id';
  }

  @override
  String get sourcesByHandReset => '重置';

  @override
  String sourcesSearchingFor(String title) {
    return '正在搜尋：$title';
  }

  @override
  String get titleFindStreams => '查看來源';

  @override
  String get titleDirectLinks => '更多來源';

  @override
  String get titleDirectFromScrapers => '依 TMDB ID 找到的來源，最佳的在前。';

  @override
  String get titleDirectFromAddons => '來自您的附加元件，最佳的在前。';

  @override
  String get titleDirectFromBoth => '來自您的附加元件和抓取器，最佳的在前。';

  @override
  String get titleStreamsFromAddons => '來自已啟用附加元件的來源';

  @override
  String get titleNoAddonHasIt => '您的附加元件都沒有此作品的來源。';

  @override
  String get titleNoDirectNotLinked => '此動漫在 TMDB 沒有對應的作品，因此找不到更多來源。';

  @override
  String get titleNoDirectNeedsKey => '應用程式沒有 TMDB 金鑰，因此找不到更多來源。';

  @override
  String get titleNoDirectKeyRefused => 'TMDB 拒絕了金鑰，因此找不到更多來源。';

  @override
  String get titleNoDirectUnreachable => '無法連線至 TMDB，因此找不到更多來源。';

  @override
  String get titleDetailRelease => '推出時間';

  @override
  String get titleDetailAwards => '獎項';

  @override
  String get titleDetailAddon => '附加元件';

  @override
  String get titleDetailImdbId => 'IMDb ID';

  @override
  String get titleStatusRumored => '傳聞中';

  @override
  String get titleStatusPlanned => '計劃中';

  @override
  String get titleStatusInProduction => '製作中';

  @override
  String get titleStatusPostProduction => '後製中';

  @override
  String get titleStatusReleased => '已上映';

  @override
  String get titleStatusReturning => '未完結';

  @override
  String get titleStatusEnded => '已完結';

  @override
  String get titleStatusPilot => '試播集';

  @override
  String get titleStatusNotReleased => '尚未推出';

  @override
  String get titleStatusOnHiatus => '暫停播出';

  @override
  String titleCreditDirector(String names) {
    return '導演：$names';
  }

  @override
  String titleCreditCreator(String names) {
    return '原創者：$names';
  }

  @override
  String titleCreditWriter(String names) {
    return '編劇：$names';
  }

  @override
  String titleNamesAndOthers(String names, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$names 及其他 $count 人',
    );
    return '$_temp0';
  }

  @override
  String get downloadIsQueued => '下載排隊中';

  @override
  String get downloadIsStarting => '正在開始下載';

  @override
  String downloadIsRunning(String percent) {
    return '下載中 $percent';
  }

  @override
  String get downloadIsPaused => '下載已暫停';

  @override
  String get downloadIsWaiting => '下載等待中';

  @override
  String downloadPercentSpoken(int percent) {
    final intl.NumberFormat percentNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String percentString = percentNumberFormat.format(percent);

    return '百分之 $percentString';
  }

  @override
  String get titleDetailWriter => '編劇';

  @override
  String get titleProduction => '製作公司';

  @override
  String titleTagline(String tagline) {
    return '「$tagline」';
  }

  @override
  String get titleSelectSource => '選擇來源';

  @override
  String get titleDownloadChecking => '檢查中…';

  @override
  String get titleDownloadSizeUnknown => '大小不明';

  @override
  String get titleDownloadToUsual => '將儲存到您的「下載」資料夾';

  @override
  String titleDownloadToFolder(String folder) {
    return '將儲存到「$folder」';
  }

  @override
  String get titleDownloadToApp => '將儲存到 SkyStream 自己的資料夾';

  @override
  String get titleDownloadNone => '這些來源都無法下載。';

  @override
  String get titleDownloadBegun => '已開始下載';

  @override
  String titleDownloadMore(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '接著還有 $countString 集，各自使用類似的來源',
      one: '接著還有 $countString 集，使用類似的來源',
    );
    return '$_temp0';
  }

  @override
  String titleDownloadFirstOf(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '所選 $countString 集的第一集';
  }

  @override
  String titleDownloadsBegun(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '正在下載 $countString 集',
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

    return '共 $totalString 集，只有 $countString 集能加入下載內容。';
  }

  @override
  String get titleDownloadOpenSettings => '開啟系統設定';

  @override
  String get titleNoEpisodesNotLinked => '此動漫在 TMDB 沒有對應的作品，因此無法列出集數。';

  @override
  String get titleNoEpisodesNeedsKey => '應用程式沒有 TMDB 金鑰，因此無法列出集數。';

  @override
  String get titleNoEpisodesKeyRefused => 'TMDB 拒絕了金鑰，因此無法列出集數。';

  @override
  String get titleNoEpisodesUnreachable => '無法連線至 TMDB，因此無法列出集數。';

  @override
  String get titleCopyOutOfReach => '無法存取已下載的檔案。記憶卡或磁碟機是否已連接？';

  @override
  String get titleSelectEpisode => '選擇集數';

  @override
  String get playerReasonLinkNotRenewed => '連結已過期，且無法重新取得';

  @override
  String get extFilesMissing => '檔案遺失';

  @override
  String get extFaultEmpty => '請輸入網址或簡碼';

  @override
  String get extFaultEmptyAddress => '請輸入網址';

  @override
  String get extFaultBadAddress => '這不是網址，也不是簡碼';

  @override
  String get extFaultNoAddress => '這不是網址';

  @override
  String get extFaultUnknownCode => '沒有儲存庫使用此簡碼。請檢查有沒有打錯。';

  @override
  String get extFaultCodeServiceBusy => '簡碼查詢服務忙碌中。請在一分鐘後重試，或直接輸入儲存庫的網址。';

  @override
  String extFaultWebPage(String what) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': '該網址是一個網頁。附加元件的網址會指向一個檔案，通常是 manifest.json。',
      'other': '該網址是一個網頁。儲存庫的網址會指向一個檔案，通常以 .json 結尾。',
    });
    return '$_temp0';
  }

  @override
  String extFaultNotARepository(String what) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': '該網址有檔案，但不是附加元件',
      'other': '該網址有檔案，但不是儲存庫',
    });
    return '$_temp0';
  }

  @override
  String get extFaultBroken => '檔案已損毀，無法讀取。只有維護者能修復。';

  @override
  String get extFaultChangedKind => '此網址的內容與先前不同。請先移除，再重新新增。';

  @override
  String get extFollowAgain => '這個網址現在是單一儲存庫，不再是儲存庫清單。請停止追蹤，然後重新新增。';

  @override
  String get extFaultEmptyList => '沒有列出任何可安裝的項目';

  @override
  String extFaultTooMany(String count) {
    return '列出的項目超過此應用程式能處理的數量（最多 $count 個）';
  }

  @override
  String extFaultNoHost(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '找不到 $host。請檢查網路連線和網址。',
      'other': '找不到該網址。請檢查網址和網路連線。',
    });
    return '$_temp0';
  }

  @override
  String extFaultNoConnection(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '無法連線至 $host。請檢查網路連線，或稍後再試。',
      'other': '無法連線。請檢查網路連線，或稍後再試。',
    });
    return '$_temp0';
  }

  @override
  String extFaultTimeout(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host 的回應時間太長，請稍後再試。',
      'other': '回應時間太長，請稍後再試。',
    });
    return '$_temp0';
  }

  @override
  String extFaultInsecure(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '與 $host 的連線不安全。請檢查裝置的日期和時間。',
      'other': '連線不安全。請檢查裝置的日期和時間。',
    });
    return '$_temp0';
  }

  @override
  String extFaultGithubProxy(String reason) {
    return '$reason如果您所在的地區封鎖了 GitHub，請開啟「GitHub 代理」。';
  }

  @override
  String get extFaultNotFound => '該網址沒有任何內容';

  @override
  String extFaultRefused(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host 拒絕回應此應用程式',
      'other': '網站拒絕回應此應用程式',
    });
    return '$_temp0';
  }

  @override
  String extFaultRateLimited(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host 要求暫停一下，請過幾分鐘再試。',
      'other': '網站要求暫停一下，請過幾分鐘再試。',
    });
    return '$_temp0';
  }

  @override
  String extFaultServerError(String known, String host, String number) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host 目前發生問題（錯誤 $number），請稍後再試。',
      'other': '伺服器目前發生問題（錯誤 $number），請稍後再試。',
    });
    return '$_temp0';
  }

  @override
  String extFaultTooLarge(String size) {
    return '檔案太大，無法載入（上限 $size）';
  }

  @override
  String get extFaultNoRoom => '您的儲存庫加起來太大。請先移除一個。';

  @override
  String get extFaultBadDownload => '下載的檔案已損毀';

  @override
  String get extFaultWrongPlugin => '下載的擴充功能與清單所列的不同，因此沒有安裝';

  @override
  String get extFaultNameClash => '有一個已安裝的擴充功能使用相同的資料夾名稱';

  @override
  String get extFaultReservedName => '此名稱保留給應用程式使用，因此無法安裝';

  @override
  String get extFaultNoSpace => '這台裝置已沒有儲存空間';

  @override
  String get extFaultMemory => '所需的記憶體超過這台裝置能提供的量';

  @override
  String get extFaultHung => '已兩次停止回應。下次啟動應用程式時會再試一次。';

  @override
  String get extFaultLoadFailed => '無法載入';

  @override
  String extFaultLoadFailedWhy(String words) {
    return '無法載入：$words';
  }

  @override
  String get playerPipRowOn => '離開應用程式後，影片也會在小視窗中繼續播放';

  @override
  String get playerPictureInPicture => '子母畫面';

  @override
  String get playerInPictureInPicture => '正在以子母畫面播放';

  @override
  String get playerBringPictureBack => '將影片移回這裡';

  @override
  String playerSpokenLeft(String time, String length) {
    return '剩餘 $time，全長 $length';
  }

  @override
  String get playerShowTimeLeft => '顯示剩餘時間';

  @override
  String get playerShowTimePlayed => '顯示已播放時間';

  @override
  String get playerAutoplayNextTitle => '自動播放下一集';

  @override
  String get playerAutoplayNextOn => '一集播完後，下一集會自動開始';

  @override
  String get playerAutoplayNextOff => '會顯示下一集，但不會自動開始';

  @override
  String get settingsSkipFillerLine => '播放動漫時會略過動畫原創集和總集篇';

  @override
  String get playerBufferLength => '緩衝長度';

  @override
  String playerBufferLengthUpTo(int minutes) {
    return '最多 $minutes 分鐘';
  }

  @override
  String get playerBufferLengthNote =>
      '較長的緩衝能撐過時斷時續的連線。但仍以記憶體為限：畫質越好，能緩衝的分鐘數越少。';

  @override
  String playerBufferLengthUpToHls(int minutes) {
    return '最多 $minutes 分鐘，HLS 影片最多 2 分鐘';
  }

  @override
  String get playerDecoder => '解碼器';

  @override
  String get playerDecoderAutoLine => '最適合這台裝置的方式';

  @override
  String get playerDecoderDeviceFirst => '裝置優先';

  @override
  String get playerDecoderDeviceFirstLine => '裝置無法解碼的部分由應用程式解碼';

  @override
  String get playerDecoderAppFirst => '應用程式優先';

  @override
  String get playerDecoderAppFirstLine => '畫面異常時可以試試。較耗電';

  @override
  String get playerDecoderDeviceOnly => '僅限裝置';

  @override
  String get playerDecoderDeviceOnlyLine => '裝置無法解碼的內容就不會播放';

  @override
  String get playerDecoderAppSound => '畫面由裝置解碼，聲音由應用程式解碼';

  @override
  String get playerDecoderAppSoundLine => '沒有聲音或聲音斷斷續續時可以試試';

  @override
  String get playerDecoderDeviceSound => '畫面由裝置解碼，聲音以裝置優先';

  @override
  String get playerDecoderDeviceSoundLine => '應用程式只解碼裝置無法解碼的聲音';

  @override
  String get playerDecoderSwitchOn => '由顯示卡解碼影片，較省電';

  @override
  String get playerDecoderSwitchOff => '由處理器解碼影片。畫面異常時可能有幫助';

  @override
  String get playerNightMode => '夜間音效';

  @override
  String get playerNightModeLine => '讓小聲的對白變大聲，並降低吵鬧場景的音量';

  @override
  String get playerNightModeNotHls => '讓小聲的對白變大聲，並降低吵鬧場景的音量，但不適用於 HLS 影片';

  @override
  String get playerPassthrough => '音訊直通';

  @override
  String get playerPassthroughAutoLine => '電視或擴大機支援時，會直接收到原始聲音，例如 Dolby';

  @override
  String get playerPassthroughOffLine => '由這台裝置解碼聲音。聽不到聲音時可以試試';

  @override
  String get playerPassthroughNightMode => '開啟夜間音效時不使用';

  @override
  String get playerPassthroughAppSound => '由應用程式解碼聲音時不使用';

  @override
  String get playerAdvanced => '進階';

  @override
  String get playerToneMapping => '色調映射';

  @override
  String get playerToneMappingNote =>
      'HDR 影片在不支援 HDR 的螢幕上的顯示方式。影片太暗或顏色太淡時，請試試其他選項。';

  @override
  String get playerDeinterlace => '去交錯';

  @override
  String get playerDeinterlaceNote => '消除電視錄影在畫面移動時出現的細線。';

  @override
  String get playerBackgroundAudio => '在背景繼續播放';

  @override
  String get playerBackgroundAudioLine => '開啟其他應用程式或關閉螢幕後，仍可聽到影片的聲音';

  @override
  String get settingsCrashNotice => 'SkyStream 上次意外關閉。';

  @override
  String settingsCrashNoticeWay(String settings, String section, String page) {
    return '您可以在「$settings › $section › $page」儲存報告。';
  }

  @override
  String get settingsCrashNoticeShare => '分享報告';

  @override
  String get settingsCrashNoticeSave => '儲存報告…';

  @override
  String get settingsResetAlso =>
      '下載內容，以及進度同步服務和 Debrid 的登入資訊會保留。字幕服務的帳戶和您自己的 API 金鑰會從應用程式中移除。';

  @override
  String get settingsResetConfirm => '重置';

  @override
  String get settingsResetClearing => '清除中…';

  @override
  String get settingsResetDone => '設定、收藏和觀看紀錄已清除。';

  @override
  String get settingsResetRefused => '無法重置。沒有變更任何內容。';

  @override
  String get settingsResetNeedsRoom => '可能需要一些可用空間。';

  @override
  String get settingsResetPartly => '部分內容無法清除。';

  @override
  String get settingsResetAgain => '請重新啟動 SkyStream 後再試一次。可能需要一些可用空間。';

  @override
  String get settingsFactoryStays =>
      '已完成的下載會留在這台裝置上，但 SkyStream 不會再列出。完成後 SkyStream 會關閉。再次開啟即可重新開始。';

  @override
  String get settingsFactorySure => '我了解此動作無法復原';

  @override
  String get settingsFactoryStopped =>
      '重置已停止。未完成的下載可能已經刪除，其他內容都維持原狀。請釋放一些空間後再試一次。';

  @override
  String get settingsFactoryDownloads => '無法刪除未完成的下載。';

  @override
  String get settingsFactoryDownloadsOff => '重新啟動 SkyStream 後，就能再次使用下載功能。';

  @override
  String get settingsFactorySignIns => '無法刪除您的登入資訊：系統密碼庫已鎖定或沒有回應。';

  @override
  String get settingsFactoryRest => '刪除其餘項目';

  @override
  String get settingsFactoryRefused =>
      'Android 不允許 SkyStream 刪除自己的資料。您可以在系統的「應用程式資訊」頁面刪除：先選擇「儲存空間」，再選擇「清除資料」。';

  @override
  String get settingsFactoryOpenSettings => '開啟應用程式資訊';

  @override
  String get settingsFactoryDone => '完成。再次開啟 SkyStream 即可重新開始。';

  @override
  String get settingsFactoryUnfinished =>
      'SkyStream 還無法刪除所有內容。可能有其他應用程式仍開著某個檔案。';

  @override
  String get settingsResetOnly => '重置設定';

  @override
  String get settingsResetOnlyLine => '您的設定會恢復為預設值，和設定一起儲存的登入資訊也會移除。其他內容都會保留。';

  @override
  String get settingsSearch => '搜尋設定';

  @override
  String get settingsLogs => '記錄';

  @override
  String get settingsLogsNote =>
      '應用程式最近的活動，最新的在最上面。報告也包含這些內容，以及最近的當機記錄和裝置資訊。其中可能有片名、網站和資料夾名稱；密碼和金鑰已移除。';

  @override
  String get settingsLogsEmpty => '還沒有任何記錄。';

  @override
  String get settingsReportSaveAs => '儲存…';

  @override
  String get settingsReportSave => '儲存報告';

  @override
  String get settingsReportSaveLine => '以文字檔存到 Download/Skystream';

  @override
  String settingsReportSaved(String file) {
    return '已儲存為 $file';
  }

  @override
  String get settingsReportFailed => '無法寫入報告。';

  @override
  String get settingsReportNotAllowed => 'SkyStream 沒有在此寫入檔案的權限。請在裝置的設定中允許。';

  @override
  String settingsLicenceCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 份授權條款',
    );
    return '$_temp0';
  }

  @override
  String get settingsPoweredByFlutter => '以 Flutter 打造';

  @override
  String get settingsLicencesUnread => '無法讀取授權條款。';

  @override
  String get settingsStorage => '儲存空間與重置';

  @override
  String get settingsCacheNotCleared => '部分快取無法清除。';

  @override
  String updateYouHave(String version) {
    return '目前版本：$version';
  }

  @override
  String get updateWhatsNew => '新功能';

  @override
  String get updateHide => '隱藏';

  @override
  String get updateHideLine => '按返回鍵可隱藏此畫面。下載會繼續進行。';

  @override
  String updateReady(String version) {
    return 'SkyStream $version 已可安裝。';
  }

  @override
  String updateReadyWay(String settings, String about) {
    return '請到「$settings › $about」安裝。';
  }

  @override
  String get updateNotAllowed => 'SkyStream 尚未獲准安裝應用程式。請先允許，再試一次。';

  @override
  String get updateNotOpened => '安裝程式沒有開啟，請重試。';

  @override
  String get updateGone => '下載的檔案已經不在了，請重新下載。';

  @override
  String get updateStopped => '下載已停止，請重試。';

  @override
  String get updateNoNetwork => '無法下載更新：沒有網路。';

  @override
  String get updateDamaged => '檔案已損毀，請重試。';

  @override
  String updateNoRoom(String size) {
    return '空間不足：更新需要 $size。';
  }

  @override
  String get updateNoFile => '此版本沒有適用於您裝置的檔案。';

  @override
  String get updateOpenPage => '開啟發行頁面';

  @override
  String updateUpToDate(String when) {
    return '已是最新版本 · 上次檢查：$when';
  }

  @override
  String updateIsAvailable(String version) {
    return 'SkyStream $version 已推出';
  }

  @override
  String updateComing(String percent) {
    return '下載中 · $percent';
  }

  @override
  String get updateReadyLine => '可以安裝';

  @override
  String get updateChecking => '檢查中…';

  @override
  String get updateNeverChecked => '尚未檢查';

  @override
  String get updateCheckNoNetwork => '無法檢查：沒有網路';

  @override
  String get updateCheckNoAnswer => '無法檢查：GitHub 沒有回應';

  @override
  String get updateCheckTooMany => '無法檢查：查詢次數太多，請稍後再試。';

  @override
  String get updateCheckUnread => '無法檢查：無法讀取 GitHub 的回應';

  @override
  String get providersAllOff => '您的供應商已全部停用';

  @override
  String get providersAllOffBody => '請到「擴充功能」啟用一個。';

  @override
  String get playerKeepRunningChannel => '在其他播放器中播放種子';

  @override
  String get playerKeepRunningTitle => 'SkyStream 持續執行中';

  @override
  String get playerKeepRunningText => '另一個播放器的影片由此提供。按「停止」會一併停止。';

  @override
  String get playerKeepRunningStop => '停止';

  @override
  String extFaultOtherSystem(String what, String system, String page) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': '這是 $system 附加元件。請在「$page」新增。',
      'other': '這是 $system 儲存庫。請在「$page」新增。',
    });
    return '$_temp0';
  }

  @override
  String get extHubChecking => '檢查中…';

  @override
  String extHubCheckingOf(int done, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: '正在檢查儲存庫：$done / $total…',
      one: '正在檢查 $total 個儲存庫…',
    );
    return '$_temp0';
  }

  @override
  String extHubUpdating(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '正在更新 $count 個供應商…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOffline => '離線 · 已安裝的供應商仍可使用';

  @override
  String extHubAttention(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 個需要處理',
    );
    return '$_temp0';
  }

  @override
  String extHubNotCheckedOne(String name) {
    return '無法檢查 $name';
  }

  @override
  String extHubNotCheckedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '無法檢查 $count 個儲存庫',
    );
    return '$_temp0';
  }

  @override
  String extHubUpdated(int count) {
    return '$count 個已更新';
  }

  @override
  String get extHubUpToDate => '已是最新版本';

  @override
  String get extHubAutomatic => '供應商會自動更新';

  @override
  String get extNotChecked => '尚未檢查';

  @override
  String extChecked(String when) {
    return '$when檢查過';
  }

  @override
  String get extAgoNow => '剛剛';

  @override
  String extAgoMinutes(int count) {
    return '$count 分鐘前';
  }

  @override
  String extAgoHours(int count) {
    return '$count 小時前';
  }

  @override
  String extAgoDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 天前',
    );
    return '$_temp0';
  }

  @override
  String get extRowInstalling => '安裝中…';

  @override
  String extRowUpdatingTo(String version) {
    return '正在更新至 $version…';
  }

  @override
  String get extRowUpdating => '更新中…';

  @override
  String get extRowRemoving => '移除中…';

  @override
  String get extRowLoading => '載入中…';

  @override
  String get extRowInstallFailed => '無法安裝';

  @override
  String extRowUpdateFailedTo(String version) {
    return '更新至 $version 失敗';
  }

  @override
  String get extRowUpdateFailed => '更新失敗';

  @override
  String get extRowRemoveFailed => '無法移除';

  @override
  String extRowUpdatedTo(String version) {
    return '已更新至 $version';
  }

  @override
  String get extRowUpdated => '已更新';

  @override
  String get extRowRemoved => '已移除';

  @override
  String extRowNewer(String version) {
    return '版本 $version 已推出';
  }

  @override
  String extCheckRunning(String host) {
    return '正在處理 $host 的真人驗證…';
  }

  @override
  String extCheckUnreachable(String host) {
    return '無法連線至 $host';
  }

  @override
  String extCheckBlocked(String host) {
    return '$host 封鎖了此應用程式';
  }

  @override
  String extCheckElsewhere(String host) {
    return '$host 導向了其他網站';
  }

  @override
  String extCheckNotCleared(String host) {
    return '$host 仍要求真人驗證';
  }

  @override
  String get extCheckOutdated => '需要較新版本的 Android System WebView';

  @override
  String extCheckRefused(String host) {
    return '$host 仍拒絕此應用程式';
  }

  @override
  String extCheckKeepsAsking(String host) {
    return '$host 不斷要求驗證';
  }

  @override
  String get extInstallCopy => '改從這裡安裝';

  @override
  String extInstallNamed(String name) {
    return '安裝 $name';
  }

  @override
  String extInstallCopyNamed(String name) {
    return '改從這裡安裝 $name';
  }

  @override
  String get extNotInAnyRepository => '不在任何儲存庫中';

  @override
  String get extBadgeDown => '故障';

  @override
  String get extBadgeSlow => '緩慢';

  @override
  String get extBadgeBeta => '測試版';

  @override
  String get extBadgeNew => '新';

  @override
  String extCountProviders(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString 個供應商',
    );
    return '$_temp0';
  }

  @override
  String extCountInstalled(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString 個已安裝';
  }

  @override
  String extCountNew(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString 個新項目';
  }

  @override
  String get extRepoEmpty => '沒有列出任何項目';

  @override
  String get extRepoFailed => '無法載入';

  @override
  String extRepoFrom(String name) {
    return '來自 $name';
  }

  @override
  String extCollectionFollows(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '正在追蹤 $countString 個儲存庫',
    );
    return '$_temp0';
  }

  @override
  String get extSectionListed => '儲存庫中的項目';

  @override
  String extSearchHint(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '搜尋供應商（$countString）',
      zero: '搜尋供應商',
    );
    return '$_temp0';
  }

  @override
  String extNoMatch(String query) {
    return '沒有符合「$query」的供應商';
  }

  @override
  String get extNothingInstalled => '還沒有安裝任何項目。開啟下方的儲存庫即可安裝供應商。';

  @override
  String get extFirstRunTitle => '新增儲存庫來取得供應商';

  @override
  String get extFirstRunBody => '儲存庫會列出您可以安裝的供應商。請貼上網址或輸入簡碼。';

  @override
  String get extAddRepository => '新增儲存庫';

  @override
  String get refreshRepository => '重新整理';

  @override
  String extensionSystemOff(String system) {
    return '$system 已停用';
  }

  @override
  String extFormSubtitle(String version) {
    return '設定 · 版本 $version';
  }

  @override
  String get extFormProviders => '供應商';

  @override
  String get extFormNoneOn => '供應商已全部停用';

  @override
  String get extFormAddress => '網站網址';

  @override
  String get extFormAddressOwn => '擴充功能的預設網址';

  @override
  String get extFormAddressOther => '其他網址…';

  @override
  String get extFormNothing => '這裡沒有可設定的項目。';

  @override
  String get extFormSwitchOn => '啟用後才能看到所有設定。';

  @override
  String get extFormNotRunning => '擴充功能目前沒有執行';

  @override
  String get extFormReading => '正在讀取設定…';

  @override
  String extFormMissing(String reason) {
    return '部分設定可能沒有顯示：$reason';
  }

  @override
  String get extFormDiscardTitle => '捨棄變更？';

  @override
  String get extFormDiscard => '捨棄';

  @override
  String get extFormKeepEditing => '繼續編輯';

  @override
  String get extFormNotSaved => '無法儲存。您的變更還在這裡，請重試。';

  @override
  String get extFormNoRoom => '無法儲存：這台裝置的空間不足。您的變更還在這裡。請釋放一些空間，再儲存一次。';

  @override
  String get extFormSaved => '設定已儲存';

  @override
  String extFormProvidersOff(int off, int all) {
    String _temp0 = intl.Intl.pluralLogic(
      off,
      locale: localeName,
      other: '$all 個供應商中有 $off 個已停用',
    );
    return '$_temp0';
  }

  @override
  String extSwapUnknown(String version, String repoName) {
    return '這會以 $repoName 提供的版本 $version 取代您現有的擴充功能，之後也只會從 $repoName 取得更新。';
  }

  @override
  String extSwapKeeps(String repoName) {
    return '您在此擴充功能中的設定（包括密碼）會留給現有的擴充功能，換回來時就會恢復。新安裝的擴充功能會從頭開始。只有在您信任 $repoName 時才安裝。';
  }

  @override
  String playerGoOnFrom(String time) {
    return '從 $time 繼續';
  }

  @override
  String playerGoOnFromOtherDevice(String time) {
    return '從 $time 繼續，也就是您在另一台裝置上停下的地方';
  }

  @override
  String extInstallFrom(String name) {
    return '從 $name 安裝';
  }

  @override
  String get extDetailUpdatesFrom => '更新來自';

  @override
  String get extDetailAlsoIn => '也收錄於';

  @override
  String extDetailVersionNewer(String version, String newer) {
    return '$version（有新版本 $newer）';
  }

  @override
  String get extDetailAuthors => '作者';

  @override
  String get extDetailLanguages => '語言';

  @override
  String get extDetailTypes => '內容種類';

  @override
  String get extDetailSize => '大小';

  @override
  String get extDetailPackage => '套件 ID';

  @override
  String get extDetailUnlisted => '仍可繼續使用，但不會再收到更新';

  @override
  String extDetailUndo(String name) {
    return '從 $name 重新安裝即可復原';
  }

  @override
  String extRemoveBody(String name) {
    return '從 $name 加入的收藏會保留。您在此擴充功能中的設定（包括密碼）會留在這台裝置上，直到您刪除這些設定為止。';
  }

  @override
  String get extForget => '刪除設定';

  @override
  String extForgetTitle(String name) {
    return '刪除 $name 的設定？';
  }

  @override
  String get extForgetBody => '此擴充功能存放在這台裝置上的所有資料都會被刪除，包括密碼。重新安裝後會從頭開始。';

  @override
  String extForgotten(String name) {
    return '已刪除 $name 的設定';
  }

  @override
  String extToastInstalled(String name) {
    return '已安裝 $name';
  }

  @override
  String extToastUpdated(String name) {
    return '已更新 $name';
  }

  @override
  String extToastInstallFailed(String name) {
    return '無法安裝 $name';
  }

  @override
  String extToastUpdateFailed(String name) {
    return '無法更新 $name';
  }

  @override
  String extToastRemoveFailed(String name) {
    return '無法移除 $name';
  }

  @override
  String extRemoveRepoGoes(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '這會移除儲存庫，以及從中安裝的 $countString 個供應商。',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveRepoOnly => '這會移除儲存庫。';

  @override
  String get extRemoveRepoNothing => '沒有從中安裝任何項目。';

  @override
  String extRemoveRepoMoves(int count, String name) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString 個供應商會保留，並改從 $name 取得更新。',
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
      other: '$countString 個供應商會保留，但不會再收到更新。',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveRepoSettings => '被移除項目的設定（包括密碼）會留在這台裝置上。';

  @override
  String extRemoveRepoUnfollows(String name) {
    return '這會停止追蹤 $name。';
  }

  @override
  String get extRemoveRepoChanged => '在此期間情況有變。';

  @override
  String extSwapRemoved(String version, String repoName) {
    return '這會從 $repoName 安裝版本 $version，之後也只會從 $repoName 取得更新。';
  }

  @override
  String extSwapLeft(String repoName) {
    return '已移除的擴充功能在這台裝置上留下的資料（包括密碼）會繼續分開保留，新安裝的擴充功能無法讀取。只有在您信任 $repoName 時才安裝。';
  }

  @override
  String get debrid => 'Debrid';

  @override
  String get debridAbout => '透過您的 Debrid 服務，以直接連結播放種子。';

  @override
  String get debridNotPremium => '不是付費帳戶';

  @override
  String debridCodeRefused(String service) {
    return '$service 不再接受此金鑰';
  }

  @override
  String get debridCodeUnread => '目前無法讀取已儲存的金鑰';

  @override
  String get debridStoreUnread => '目前無法讀取安全保管區';

  @override
  String get debridService => '服務';

  @override
  String get debridCode => '金鑰';

  @override
  String get debridShowCode => '顯示金鑰';

  @override
  String debridCodeFrom(String page) {
    return '請從 $page 複製。';
  }

  @override
  String debridCodeNeeded(String service) {
    return '請輸入您的 $service 金鑰。';
  }

  @override
  String debridCodeNeededUnread(String service) {
    return '請輸入您的 $service 金鑰。目前無法讀取已儲存的金鑰。';
  }

  @override
  String get debridCodeSaved => '已儲存金鑰。';

  @override
  String get debridReplace => '更換';

  @override
  String debridCodeWrong(String service) {
    return '$service 表示此金鑰有誤。請從您的帳戶頁面重新複製。';
  }

  @override
  String debridNoAnswer(String service) {
    return '$service 沒有及時回應。';
  }

  @override
  String get debridOffline => '您似乎已離線。';

  @override
  String debridTrouble(String service) {
    return '$service 目前發生問題。';
  }

  @override
  String debridTooMany(String service) {
    return '$service 收到太多要求。請等一分鐘。';
  }

  @override
  String debridBlocked(String service) {
    return '$service 拒絕了此網路。原因可能是 VPN 或您的電信業者。';
  }

  @override
  String debridLocked(String service) {
    return '$service 已鎖定此帳戶。';
  }

  @override
  String debridSays(String service, String message) {
    return '$service 表示：$message';
  }

  @override
  String debridAnswerUnread(String service) {
    return 'SkyStream 無法讀取 $service 的回應。請稍後再試。';
  }

  @override
  String get debridNotSaved => '無法儲存金鑰。磁碟是否已滿？';

  @override
  String get debridNotDeleted => '無法刪除金鑰。磁碟是否已滿？';

  @override
  String get debridCodeUnreadNote => '目前無法讀取已儲存的金鑰。在能夠讀取之前，Debrid 會停用。';

  @override
  String get debridStoreUnreadNote => '目前無法讀取安全保管區。在能夠讀取之前，存放在其中的金鑰無法使用。';

  @override
  String get debridDisconnectBody => '已儲存的金鑰會被刪除。如果要再次連結，需要重新輸入。';

  @override
  String get libraryReasonDebridSignIn => '請登入您的 Debrid 服務';

  @override
  String get libraryReasonDebridAccount => 'Debrid 帳戶目前無法接受更多內容';

  @override
  String get libraryReasonDebridFetch => '您的 Debrid 服務無法取得此內容';

  @override
  String get libraryDebridFetches => '您的 Debrid 服務正在取得此內容';

  @override
  String get libraryNoticeOpen => '開啟 SkyStream 即可繼續。';

  @override
  String libraryNoticeCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString 項下載',
    );
    return '$_temp0';
  }

  @override
  String libraryNoticeFinishedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 項下載已完成',
    );
    return '$_temp0';
  }

  @override
  String libraryNoticeStoppedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 項下載已停止',
    );
    return '$_temp0';
  }

  @override
  String get libraryNoticeNoMemory => '正在等待這台裝置有更多可用記憶體';

  @override
  String extInstallAll(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '全部安裝（$countString）';
  }

  @override
  String get extAllInstalled => '已全部安裝';

  @override
  String get extStop => '停止';

  @override
  String extInstallingOf(int at, int total) {
    final intl.NumberFormat atNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String atString = atNumberFormat.format(at);
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return '正在安裝 $atString / $totalString…';
  }

  @override
  String extCountFailed(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString 個失敗';
  }

  @override
  String get extInstallStopped => '已停止';

  @override
  String extCountElsewhere(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString 個來自其他儲存庫',
    );
    return '$_temp0';
  }

  @override
  String extInstalledFrom(String name) {
    return '安裝自 $name';
  }

  @override
  String get extStopFollowing => '停止追蹤';

  @override
  String extStopFollowingAsk(String name) {
    return '停止追蹤 $name？';
  }

  @override
  String get extStopFollowingBody => '由此合集新增的儲存庫及其擴充功能都會保留。合集之後新列出的儲存庫不會再加入。';

  @override
  String get extCollectionBrought => '由此合集新增的儲存庫';

  @override
  String extCollectionMissing(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '合集另外列出的 $count 個不在這裡。',
    );
    return '$_temp0';
  }

  @override
  String get extCollectionBroughtNone => '合集列出的儲存庫都不在這裡。';

  @override
  String get extAddHelp => '請貼上網址或輸入簡碼。';

  @override
  String get extAddField => '儲存庫網址或簡碼';

  @override
  String get extAddPaste => '貼上';

  @override
  String get extAddNothingToPaste => '沒有可貼上的文字';

  @override
  String get extAddAdd => '新增';

  @override
  String get extAddAdding => '新增中…';

  @override
  String extAddReading(int done, int total) {
    return '儲存庫：$done / $total…';
  }

  @override
  String extAddOpenPage(String page) {
    return '開啟「$page」';
  }

  @override
  String extAddAdded(String name, String what) {
    return '已新增 $name · $what';
  }

  @override
  String extAddAddedNamed(String name) {
    return '已新增 $name';
  }

  @override
  String extAddFollowed(int count, String name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已從 $name 新增 $count 個儲存庫',
    );
    return '$_temp0';
  }

  @override
  String extAddFollowedSome(int count, int total, String name) {
    return '$name 共有 $total 個儲存庫，已新增 $count 個';
  }

  @override
  String extAddAlready(String name) {
    return '已經新增過 · $name';
  }

  @override
  String get extSettingsNeedsAttention => '設定，需要處理';

  @override
  String extNewsUpdatedOne(String name) {
    return '已更新 $name';
  }

  @override
  String extNewsUpdatedTwo(String first, String second) {
    return '已更新 $first 和 $second';
  }

  @override
  String extNewsUpdated(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 個供應商已更新',
    );
    return '$_temp0';
  }

  @override
  String extNewsFreshOne(String name) {
    return '新供應商：$name';
  }

  @override
  String extNewsFreshTwo(String first, String second) {
    return '新供應商：$first 和 $second';
  }

  @override
  String extNewsFresh(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 個新供應商',
    );
    return '$_temp0';
  }

  @override
  String extNewsUpdatedExtensions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 個擴充功能已更新',
    );
    return '$_temp0';
  }

  @override
  String extNewsFreshOneExtension(String name) {
    return '新擴充功能：$name';
  }

  @override
  String extNewsFreshTwoExtensions(String first, String second) {
    return '新擴充功能：$first 和 $second';
  }

  @override
  String extNewsFreshExtensions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 個新擴充功能',
    );
    return '$_temp0';
  }

  @override
  String extSwapMayKeep(String repoName) {
    return '無法確定您在此擴充功能中的設定屬於哪個儲存庫，因此新安裝的擴充功能可能會讀取這些設定，包括密碼。只有在您信任 $repoName 時才安裝。';
  }

  @override
  String extSwapGets(String repoName) {
    return '您在此擴充功能中的設定（包括密碼）原本就屬於 $repoName 的擴充功能，因此新安裝的擴充功能會取得這些設定。只有在您信任 $repoName 時才安裝。';
  }

  @override
  String extSwapKeepsFor(String source, String repoName) {
    return '您在此擴充功能中的設定（包括密碼）是為 $source 的擴充功能保留的。新安裝的擴充功能無法讀取。只有在您信任 $repoName 時才安裝。';
  }

  @override
  String extSwapGoesBack(String repoName) {
    return '您在此擴充功能中的設定（包括密碼）會留給現有的擴充功能。新安裝的擴充功能會取回您先前使用 $repoName 的擴充功能時所做的設定。只有在您信任 $repoName 時才安裝。';
  }

  @override
  String extKeptFrom(String source) {
    return '已保留 $source 的擴充功能設定。現有的擴充功能無法讀取。';
  }

  @override
  String get extKeptOld => '已保留先前的設定，但無法確定屬於哪個儲存庫。現有的擴充功能無法讀取。';

  @override
  String get extKeptUse => '在這裡使用';

  @override
  String extKeptUseFrom(String source) {
    return '使用 $source 的設定';
  }

  @override
  String get extKeptUseOld => '使用先前的設定';

  @override
  String extKeptTitle(String name) {
    return '在這裡使用 $name 的這些設定？';
  }

  @override
  String extKeptBody(String name, String source, String repoName) {
    return '您為 $source 所做的設定（包括密碼）之後可由現有的 $name 讀取，而您在現有的 $name 中所做的設定會被刪除。只有在您信任 $repoName 時才這麼做。';
  }

  @override
  String extKeptBodyOld(String name, String repoName) {
    return '無法確定這些設定屬於哪個儲存庫。這些設定（包括密碼）之後可由現有的 $name 讀取，而您在現有的 $name 中所做的設定會被刪除。只有在您信任 $repoName 時才這麼做。';
  }

  @override
  String extKeptUsed(String name) {
    return '$name 已改用這些設定';
  }

  @override
  String get titleChannelDetails => '頻道詳情';

  @override
  String playerQualityLowered(String quality, String better) {
    return '目前畫質為 $quality。$better 對這台裝置的負擔太重。';
  }

  @override
  String get titleDownloadByDebrid => '將由您的 Debrid 服務取得此內容';

  @override
  String get titleDownloadAllByDebrid => '將由您的 Debrid 服務取得這些集數';

  @override
  String titleDebridRefused(String service) {
    return '$service 拒絕了金鑰';
  }

  @override
  String titleDebridRefusedWay(
    String settings,
    String accounts,
    String debrid,
  ) {
    return '請到「$settings › $accounts › $debrid」重新輸入。';
  }

  @override
  String extRowMoved(String name) {
    return '更新現在改由 $name 提供';
  }

  @override
  String get extAboutProvider => '關於此供應商';

  @override
  String extHubPaused(String system) {
    return '$system 停用時會暫停更新';
  }

  @override
  String get extNuvioSwitch => 'Nuvio 抓取器';

  @override
  String get extNuvioOn => '和您的其他擴充功能一起尋找電影與影集的來源。';

  @override
  String get extNuvioOff => '已停用：不會向任何抓取器查詢來源。不會移除任何項目。';

  @override
  String get extLeftForgetOne => '刪除設定';

  @override
  String get extLeftForget => '刪除設定';

  @override
  String extLeftBehind(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString 個供應商仍留有設定',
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
      other: '$countString 個仍留有設定',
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
      other: '刪除 $countString 個供應商的設定？',
    );
    return '$_temp0';
  }

  @override
  String get extLeftBody => '密碼也會一併刪除。此動作無法復原。';

  @override
  String extLeftForgotten(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已刪除 $countString 個供應商的設定',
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
      other: '無法刪除 $countString 個供應商的設定',
    );
    return '$_temp0';
  }

  @override
  String get extLeftNone => '已沒有可刪除的設定';

  @override
  String extHubUpdatingExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '正在更新 $countString 個擴充功能…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineExtensions => '離線 · 已安裝的擴充功能仍可使用';

  @override
  String get extHubAutomaticExtensions => '擴充功能會自動更新';

  @override
  String extCountExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString 個擴充功能',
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
      other: '搜尋擴充功能（$countString）',
      zero: '搜尋擴充功能',
    );
    return '$_temp0';
  }

  @override
  String extNoMatchExtensions(String query) {
    return '沒有符合「$query」的擴充功能';
  }

  @override
  String get extNothingInstalledExtensions => '還沒有安裝任何項目。開啟下方的儲存庫即可安裝擴充功能。';

  @override
  String get extFirstRunExtensionsTitle => '新增儲存庫來取得擴充功能';

  @override
  String get extFirstRunExtensionsBody => '儲存庫會列出您可以安裝的擴充功能。請貼上網址或輸入簡碼。';

  @override
  String extRemoveRepoGoesExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '這會移除儲存庫，以及從中安裝的 $countString 個擴充功能。',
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
      other: '$countString 個擴充功能會保留，但不會再收到更新。',
    );
    return '$_temp0';
  }

  @override
  String get extAboutExtension => '關於此擴充功能';

  @override
  String get extAboutScraper => '關於此抓取器';

  @override
  String extRemoveBodyBookmarks(String name) {
    return '從 $name 加入的收藏會保留。';
  }

  @override
  String get extAddHelpLink => '請貼上網址或 cloudstreamrepo:// 連結，或輸入簡碼。';

  @override
  String get extAddsRepositories => '會加入其他儲存庫';

  @override
  String extNamesAndMore(String names, int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$names 及其他 $countString 個';
  }

  @override
  String extRowNewerPaused(String version, String system) {
    return '版本 $version 已就緒，會在 $system 啟用後安裝。';
  }

  @override
  String extAddedBy(String name) {
    return '由 $name 新增';
  }

  @override
  String extOpenSite(String host) {
    return '開啟 $host';
  }

  @override
  String extSupportCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '訊息（$countString）';
  }

  @override
  String get extWindowOpening => '正在開啟設定…';

  @override
  String get extWindowOpeningMessages => '正在開啟訊息…';

  @override
  String get extWindowNone => '已沒有設定視窗';

  @override
  String get extWindowNoMessages => '已沒有訊息';

  @override
  String get extWindowNotOpened => '無法開啟擴充功能的視窗';

  @override
  String get extWindowApplying => '正在套用設定…';

  @override
  String get extWindowApplied => '已套用設定';

  @override
  String get extWindowNotApplied => '已儲存，但目前無法載入';

  @override
  String get extWindowStopped => '擴充功能的視窗已停止運作';

  @override
  String extWhy(String what, String why) {
    return '$what：$why';
  }

  @override
  String get libraryOnlyOneHere => '這台裝置的記憶體較少，因此只會使用一個';

  @override
  String get extFormPassword => '已儲存密碼';

  @override
  String get extFormPasswordShut => '已儲存密碼，但目前無法讀取';

  @override
  String get extFormPasswordLost => '已無法讀取儲存的密碼';

  @override
  String get extFormPasswordReplace => '更換';

  @override
  String get extFormPasswordRemove => '移除';

  @override
  String get extFormPasswordGoes => '儲存後就會移除';

  @override
  String get extFormPasswordEmpty => '留空即可保留已儲存的密碼。';

  @override
  String get extFormNoNumber => '這不是數字';

  @override
  String get extFormNotChosen => '未選擇';

  @override
  String get extFormDefaults => '使用預設值';

  @override
  String get extFormShut => '目前無法讀取已儲存的密碼，因為這台裝置的安全保管區沒有回應。在能夠讀取之前，此抓取器不會執行。';

  @override
  String get extFormLost => '部分已儲存的設定在這台裝置上已無法讀取。請重新輸入並儲存，此抓取器才會執行。';

  @override
  String get extFormKeyShut =>
      '無法儲存：這台裝置的安全保管區沒有回應。您的變更還在這裡。請重試，或選擇「仍要儲存」：這樣您必須重新輸入為抓取器儲存的所有其他密碼。';

  @override
  String get extFormUnread => '目前無法讀取已儲存的設定。這些設定會保留。';

  @override
  String extFormNoFields(String reason) {
    return '$reason。已儲存的設定會保留。';
  }

  @override
  String extCountScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString 個抓取器',
    );
    return '$_temp0';
  }

  @override
  String extCountOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString 個已啟用';
  }

  @override
  String extCountGone(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString 個已移除';
  }

  @override
  String get extNotCheckedNow => '未檢查';

  @override
  String extSearchHintScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '搜尋抓取器（$countString）',
      zero: '搜尋抓取器',
    );
    return '$_temp0';
  }

  @override
  String extNoMatchScrapers(String query) {
    return '沒有符合「$query」的抓取器';
  }

  @override
  String get extNothingOn => '沒有啟用任何抓取器。開啟下方的儲存庫即可啟用。';

  @override
  String get extFirstRunScrapersTitle => '新增儲存庫來取得抓取器';

  @override
  String get extFirstRunScrapersBody => '儲存庫會列出您可以啟用的抓取器。請貼上儲存庫的網址。';

  @override
  String extHubUpdatingScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '正在更新 $countString 個抓取器…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineScrapers => '離線 · 您的抓取器會維持原狀';

  @override
  String get extHubAutomaticScrapers => '抓取器會自動更新';

  @override
  String get extTest => '測試';

  @override
  String get extTesting => '測試中…';

  @override
  String extTestSources(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString 個來源',
    );
    return '$_temp0';
  }

  @override
  String extTestHeight(String height) {
    return '最高 ${height}p';
  }

  @override
  String get extTestNone => '找不到測試作品的來源';

  @override
  String get extTestNoneWhy => '小型或地區性網站的抓取器可能只是剛好沒有此作品';

  @override
  String get extTestFailed => '測試失敗';

  @override
  String extTestFailedWhy(String reason) {
    return '測試失敗：$reason';
  }

  @override
  String get extPasswordMissing => '缺少密碼';

  @override
  String get extPasswordMissingWhy => '這台裝置無法讀取先前儲存的密碼。請在此抓取器的設定中重新輸入。';

  @override
  String extLeftOut(String name) {
    return '無法與 $name 同時執行';
  }

  @override
  String get extLeftOutWhy => '兩個抓取器只能啟用其中一個。要使用這一個，必須停用另一個';

  @override
  String get extBadgeOffByDefault => '預設停用';

  @override
  String get extBadgeLimited => '來源較少';

  @override
  String get extBadgeNotHere => '不適用此裝置';

  @override
  String get extMarkOffByDefault => '作者預設將此抓取器停用，由您決定是否啟用';

  @override
  String get extMarkLimited => '作者表示此抓取器能找到的來源很少';

  @override
  String get extMarkNotHere => '此抓取器是為其他類型的裝置設計的，因此無法在這裡啟用';

  @override
  String get extDetailFormats => '格式';

  @override
  String get extTurnAllOn => '全部啟用';

  @override
  String get extTurnAllOff => '全部停用';

  @override
  String extTurnedOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已啟用 $countString 個抓取器',
      zero: '原本就已全部啟用',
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
      other: '已停用 $countString 個抓取器',
      zero: '原本就已全部停用',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveScrapers =>
      '此儲存庫的抓取器會連同設定和密碼從這台裝置上移除。如果其他儲存庫的抓取器也使用某些設定，這些設定會保留。';

  @override
  String extRemoveScrapersOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '此儲存庫有 $countString 個抓取器已啟用。',
      zero: '此儲存庫的抓取器都沒有啟用。',
    );
    return '$_temp0';
  }

  @override
  String get extAddHelpAddress => '請貼上 Nuvio 儲存庫的資訊清單網址。';

  @override
  String get extAddFieldAddress => '儲存庫網址';

  @override
  String get libraryFolderLost => '將儲存到 SkyStream 自己的資料夾。應用程式已無法再使用您先前的下載資料夾。';

  @override
  String migrationPartFailed(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': '無法移轉您的設定。',
      'secrets': '無法移轉您的登入資訊。',
      'history': '無法移轉您的觀看紀錄。',
      'library': '無法移轉您的收藏。',
      'downloads': '無法移轉您的下載內容。',
      'extensionData': '無法移轉擴充功能儲存的資料。',
      'extensions': '無法移轉您的擴充功能。',
      'other': '無法移轉媒體庫的部分內容。',
    });
    return '$_temp0';
  }

  @override
  String get migrationPartHint => '請重試，或略過此部分。這部分內容會留在這台裝置上。';

  @override
  String migrationStoppedAt(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': '在處理您的設定時停止了。',
      'secrets': '在處理您的登入資訊時停止了。',
      'history': '在處理您的觀看紀錄時停止了。',
      'library': '在處理您的收藏時停止了。',
      'downloads': '在處理您的下載內容時停止了。',
      'extensionData': '在處理擴充功能儲存的資料時停止了。',
      'extensions': '在處理您的擴充功能時停止了。',
      'other': '在處理媒體庫的部分內容時停止了。',
    });
    return '$_temp0請重試，或略過此部分。這部分內容會留在這台裝置上。';
  }

  @override
  String get migrationStoppedAgain => '請重試，或略過其餘部分。其餘內容會留在這台裝置上。';

  @override
  String get migrationNoRoom => '這台裝置已沒有可用空間。';

  @override
  String get migrationNoRoomHint =>
      '請釋放一些空間後重試。您也可以現在就開啟 SkyStream，下次啟動時會再試一次。';

  @override
  String get migrationNoRoomOnly => '請釋放一些空間後重試。';

  @override
  String get migrationNotRead => '媒體庫更新沒有完成。';

  @override
  String get migrationNotReadHint => '請重試。您也可以現在就開啟 SkyStream，下次啟動時會再試一次。';

  @override
  String get migrationTryAgain => '重試';

  @override
  String get migrationContinue => '略過此部分';

  @override
  String get migrationContinueRest => '略過其餘部分';

  @override
  String get migrationNotNow => '暫時不要';

  @override
  String get importNewsTitle => '舊版本的內容沒有全部移轉過來';

  @override
  String importNewsPart(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': '設定',
      'secrets': '登入資訊',
      'history': '觀看紀錄',
      'library': '我的收藏',
      'downloads': '下載內容',
      'extensionData': '擴充功能儲存的資料',
      'extensions': '擴充功能',
      'other': '媒體庫的部分內容',
    });
    return '$_temp0';
  }

  @override
  String importNewsStays(String settings, String app) {
    return '舊版本的資料仍在這台裝置上。請現在重試，或稍後到「$settings › $app」重試。';
  }

  @override
  String importNewsExtensions(int count, String settings) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '有 $count 個擴充功能需要重新安裝',
    );
    return '$_temp0，請前往「$settings」。';
  }

  @override
  String importNewsSignIns(String settings, String accounts) {
    return '如果您先前登入過進度同步服務，請到「$settings › $accounts」重新登入。';
  }

  @override
  String get homeNoPageBody => '您的擴充功能沒有可在首頁顯示的頁面。請到「探索」或用「搜尋」尋找作品。';

  @override
  String get extAddonsTitle => '您的附加元件';

  @override
  String get extAddonsOrder => '依此順序查詢。作品的詳細資訊來自第一個能提供的附加元件。';

  @override
  String get extAddonsNone => '尚無附加元件。請用網址新增，或從下方選擇。';

  @override
  String get extAddonLink => '附加元件連結';

  @override
  String get extAddonHelp =>
      '請貼上附加元件的網址或其 stremio:// 連結。在其網站上設定好後，請複製「Install」按鈕的連結。';

  @override
  String get extAddonCatalogs => '目錄';

  @override
  String extAddonAnswered(String when) {
    return '$when有回應';
  }

  @override
  String extAddonNoAnswer(String when, String reason) {
    return '$when沒有回應：$reason';
  }

  @override
  String get extAddonNeedsSetup => '尚未設定';

  @override
  String get extAddonOffHelps => '已停用。仍會為其他附加元件提供詳細資訊和搜尋。';

  @override
  String get extAddonSetUp => '進行設定';

  @override
  String extAddonSetUpNamed(String name) {
    return '設定 $name';
  }

  @override
  String extAddonSetUpElsewhere(String host) {
    return '請在手機或電腦上前往 $host 設定，再新增取得的連結。';
  }

  @override
  String get extAddonConfigure => '在瀏覽器中設定';

  @override
  String get extAddonAgain => '重新新增';

  @override
  String extAddonAgainNamed(String name) {
    return '重新新增 $name';
  }

  @override
  String extAddonPriority(int place, int count) {
    return '優先順序：第 $place 位，共 $count 位';
  }

  @override
  String get extAddonMoveUp => '上移';

  @override
  String get extAddonMoveDown => '下移';

  @override
  String get extAddonCheck => '檢查此附加元件';

  @override
  String get extAddonHelps => '協助其他附加元件';

  @override
  String get extAddonHelpsLine => '其他附加元件沒有詳細資訊或搜尋時，由此附加元件提供。關閉後，部分作品會無法開啟。';

  @override
  String get extAddonRemoveBody =>
      '此附加元件的目錄和來源會移除。您從中加入的收藏會保留，只要其他附加元件也有這些作品，就能開啟。';

  @override
  String get extAddonRemoveHelps => '移除後仍會為其他附加元件提供詳細資訊和搜尋。';

  @override
  String extAddonReplaced(String name) {
    return '已更新 $name。新設定已取代舊設定。';
  }

  @override
  String get extAddonServer => '伺服器';

  @override
  String get extAddonGives => '提供內容';

  @override
  String get extAddonAbout => '關於此附加元件';

  @override
  String extAddonSearchHint(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '搜尋附加元件（$count）',
      zero: '搜尋附加元件',
    );
    return '$_temp0';
  }

  @override
  String extAddonNoMatch(String query) {
    return '沒有符合「$query」的附加元件';
  }

  @override
  String get extAboutCinemeta => 'Stremio 自己的電影與影集清單，附有詳細資訊';

  @override
  String get extAboutOpenSubtitles => '多種語言的字幕';

  @override
  String get extDiscoverTitle => '發掘';

  @override
  String extDiscoverFailed(String reason) {
    return '無法載入「發掘」：$reason';
  }

  @override
  String get extDiscoverEmpty => 'Stremio 的清單目前沒有內容。';

  @override
  String get extDiscoverOffline => '您目前離線。請在連上網路後重試。';

  @override
  String get extDiscoverUnread => '無法讀取 Stremio 的清單。請稍後再試。';

  @override
  String extHubCheckingAddons(int done, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: '正在檢查附加元件：$done / $total…',
      one: '正在檢查 $total 個附加元件…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineAddons => '離線 · 附加元件需要網路連線';

  @override
  String extHubNotCheckedAddons(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '無法檢查 $count 個附加元件',
    );
    return '$_temp0';
  }

  @override
  String get extHubAutomaticAddons => '附加元件會自動更新';

  @override
  String get extUpdateWebView => '更新 WebView';

  @override
  String get libraryAllDownloads => '所有下載內容';

  @override
  String extHomeShows(String name) {
    return '首頁現在顯示 $name';
  }

  @override
  String get extAddonOnExplore => '此附加元件的目錄在「探索」中';

  @override
  String get extensionPageAsks => '網頁';

  @override
  String get extListInstalled => '所有已安裝項目';

  @override
  String get extReposInUse => '使用中';

  @override
  String get extReposMore => '其他儲存庫';

  @override
  String extSearchRepositories(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '搜尋儲存庫（$countString）',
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

    return '已安裝 $countString / $totalString';
  }

  @override
  String extOnOfTotal(int count, int total) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return '已啟用 $countString / $totalString';
  }

  @override
  String playerSubtitleKeyRefused(
    String service,
    String settings,
    String accounts,
  ) {
    return '$service 不接受此金鑰。請到「$settings › $accounts」重新輸入。';
  }

  @override
  String playerSubtitleSignInRefused(
    String service,
    String settings,
    String accounts,
  ) {
    return '$service 不接受此使用者名稱或密碼。請到「$settings › $accounts」重新輸入。';
  }

  @override
  String get extReposFollowed => '追蹤中的清單';

  @override
  String playerQualityLoweredSlow(String quality, String better) {
    return '目前畫質為 $quality。連線速度太慢，無法順暢播放 $better。';
  }

  @override
  String playerSourceChangedSlow(String source, String before) {
    return '目前來源為 $source。$before 載入太慢。';
  }

  @override
  String playerTooSlowOffer(String options, String tab) {
    return '此來源載入太慢。其他選擇：$options › $tab';
  }

  @override
  String playOnDevice(String name) {
    return '在 $name 上播放';
  }

  @override
  String playOnSent(String name) {
    return '已傳送到 $name';
  }

  @override
  String playOnNotReached(String name) {
    return '$name 沒有回應。請在該裝置上開啟 SkyStream。兩台裝置必須連上同一個 Wi-Fi。';
  }

  @override
  String playOnRefused(String name) {
    return '$name 無法開啟此作品。';
  }

  @override
  String get phoneRemote => '手機遙控器';

  @override
  String get phoneRemoteLineHere => '用手機控制這台裝置上的 SkyStream';

  @override
  String get phoneRemoteLinePhone => '控制電視或電腦上的 SkyStream';

  @override
  String get remoteAllow => '允許手機控制 SkyStream';

  @override
  String get remoteAllowLine => '透過家用網路連線，不需要網際網路';

  @override
  String get remoteStepNetwork => '將手機連上同一個家用網路。';

  @override
  String remoteStepOpen(String settings, String page) {
    return '在手機上開啟 SkyStream，然後前往「$settings › $page」。';
  }

  @override
  String remoteStepChoose(String name) {
    return '在該頁面選擇 $name，並輸入此代碼：';
  }

  @override
  String get remoteScan => '或用手機相機掃描此 QR Code。';

  @override
  String get remoteQrCode => '用來連線手機的 QR Code';

  @override
  String remoteAddressHere(String address) {
    return '手機找不到這台裝置嗎？請在手機上輸入此位址：$address';
  }

  @override
  String get remoteCodeSpent => '輸入錯誤代碼的次數過多。';

  @override
  String get remotePhones => '手機';

  @override
  String get remotePhoneUnnamed => '一支手機';

  @override
  String get remoteForgetPhone => '重新連線之前，該手機無法控制這台裝置上的 SkyStream。';

  @override
  String get remoteForgetDevice => '重新連線之前，這支手機無法控制該裝置。';

  @override
  String get remoteNotSeen => '手機無法自動找到這台裝置。請在手機上輸入這台裝置的位址。';

  @override
  String get remoteNotAllowed =>
      'SkyStream 沒有在您的網路中尋找裝置的權限。請前往這台裝置的設定，在「區域網路」中允許 SkyStream。';

  @override
  String get remoteNotOpened => '無法啟用手機遙控器。';

  @override
  String get remoteNoNetwork => '這台裝置沒有連上家用網路。';

  @override
  String get remoteWindows =>
      '手機都連不上嗎？請在 Windows 中將此網路設為「私人」。如果還是不行，必須由系統管理員在防火牆中允許 SkyStream。';

  @override
  String get remoteYourDevices => '您的裝置';

  @override
  String get remoteNearby => '此網路中的裝置';

  @override
  String get remoteLooking => '正在尋找電視和電腦…';

  @override
  String remoteHowTo(String settings, String page) {
    return '在電視或電腦上開啟 SkyStream，前往「$settings › $page」並開啟此功能。兩台裝置必須連上同一個 Wi-Fi。飯店等場所的網路會將各裝置隔開，因此無法使用。';
  }

  @override
  String get remoteTypeAddress => '輸入位址';

  @override
  String get remoteTypeAddressLine => '位址顯示在電視或電腦上的代碼下方';

  @override
  String get remoteAddress => '位址';

  @override
  String get remoteAddressWrong => '這不是家用網路中的位址';

  @override
  String get remoteNobodyThere => '此位址沒有 SkyStream 回應';

  @override
  String remoteCodeHelp(String name) {
    return '請輸入 $name 上顯示的 6 位數字。';
  }

  @override
  String get remoteConnect => '連線';

  @override
  String remoteInvite(String name) {
    return '要將這支手機連線至 $name 嗎？';
  }

  @override
  String get remoteInviteBody => '連線後，這支手機就能控制該裝置上的 SkyStream。';

  @override
  String remoteInviteKnown(String name) {
    return '$name 已連線。除非您剛剛掃描了其螢幕上的 QR Code，否則請勿重新連線。';
  }

  @override
  String get remoteWrongCode => '代碼錯誤。請查看螢幕，然後重新輸入。';

  @override
  String remoteShowsNone(String name, String settings, String page) {
    return '$name 目前沒有顯示代碼。請在該裝置上開啟「$settings › $page」。';
  }

  @override
  String remoteBusy(String name) {
    return '$name 正在與另一支手機連線。請稍後再試。';
  }

  @override
  String remoteForgotten(String name) {
    return '$name 已不認得這支手機。請重新連線。';
  }

  @override
  String remoteVersions(String name) {
    return '請更新這支手機和 $name 上的 SkyStream。';
  }

  @override
  String remoteConnecting(String name) {
    return '正在連線至 $name…';
  }

  @override
  String remotePlayingOn(String name) {
    return '正在 $name 上播放';
  }

  @override
  String remoteTitleLooking(String title) {
    return '正在尋找 $title…';
  }

  @override
  String remoteTitleMissing(String title) {
    return '您的擴充功能中沒有 $title。';
  }

  @override
  String get remoteButtons => '按鍵';

  @override
  String get remoteKeyboard => '鍵盤';

  @override
  String remoteTypeOn(String name) {
    return '輸入到 $name';
  }

  @override
  String get remoteTypeHidden => '輸入欄位中已有的內容不會顯示在這裡。';

  @override
  String get remoteUp => '向上';

  @override
  String get remoteDown => '向下';

  @override
  String get profiles => '個人檔案';

  @override
  String get profilesLine => '每個人都有自己的觀看紀錄和收藏';

  @override
  String get profilesNote => '個人檔案各自擁有觀看紀錄、收藏和進度同步服務帳戶。';

  @override
  String get profilesSwitch => '點選「首頁」頂端的頭像即可切換。';

  @override
  String get profileSwitch => '切換個人檔案';

  @override
  String get profileWho => '誰正在觀看？';

  @override
  String get profileAdd => '新增個人檔案';

  @override
  String get profilesEdit => '編輯個人檔案';

  @override
  String get profileEdit => '編輯個人檔案';

  @override
  String get profileFirst => '個人檔案 1';

  @override
  String profileLocked(String name) {
    return '$name，需要 PIN 碼';
  }

  @override
  String get profileName => '名稱';

  @override
  String get profileNameNeeded => '請輸入名稱';

  @override
  String profileNameLong(int count) {
    return '最多 $count 個字元';
  }

  @override
  String profilesFull(int count) {
    return '這台裝置上的個人檔案最多 $count 個';
  }

  @override
  String get profilePin => 'PIN 碼';

  @override
  String get profilePinAsked => '開啟此個人檔案時需要輸入';

  @override
  String get profilePinChange => '變更 PIN 碼';

  @override
  String profilePinOf(String name) {
    return '$name 的 PIN 碼';
  }

  @override
  String get profilePinChoose => '設定 PIN 碼';

  @override
  String get profilePinAgain => '再次輸入 PIN 碼';

  @override
  String get profilePinDiffers => '兩次輸入的 PIN 碼不一致。請重新設定。';

  @override
  String get profilePinNote => '4 位數字';

  @override
  String profilePinWrong(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'PIN 碼錯誤。還可以試 $count 次',
    );
    return '$_temp0';
  }

  @override
  String profilePinWait(String time) {
    return 'PIN 碼錯誤次數過多。請在 $time 後重試';
  }

  @override
  String profilePinDigits(int count, int all) {
    return '已輸入 $count 位，共 $all 位';
  }

  @override
  String get profilePinDelete => '刪除最後一位數字';

  @override
  String get profilePinForgot => '忘記 PIN 碼？';

  @override
  String profileForgetTitle(String name) {
    return '從這台裝置移除個人檔案「$name」？';
  }

  @override
  String profileEmptyTitle(String name) {
    return '清空這台裝置上的個人檔案「$name」？';
  }

  @override
  String get profileForgetBody =>
      '忘記的 PIN 碼無法查看，也無法略過。此操作會刪除該個人檔案在這台裝置上的觀看紀錄、收藏、已觀看標記，以及進度同步服務的登入資訊。';

  @override
  String get profileForget => '移除';

  @override
  String get profileEmpty => '清空';

  @override
  String get profileDelete => '刪除個人檔案';

  @override
  String profileDeleteTitle(String name) {
    return '刪除個人檔案「$name」？';
  }

  @override
  String get profilesResetOthers => '這台裝置上的其他個人檔案及其中的所有內容都會刪除。';

  @override
  String get profileDeleteBody =>
      '此操作會刪除該個人檔案的觀看紀錄、收藏、已觀看標記，以及進度同步服務的登入資訊。如果已開啟同步，您其他裝置上的也會一併刪除。';

  @override
  String get profileKeptApart => '各自獨立';

  @override
  String get profileOwnHistory => '觀看紀錄、收藏、已觀看標記';

  @override
  String get profileOwnHistoryNote => '個人檔案之間互不共用';

  @override
  String get profileOwnTrackers => '進度同步服務帳戶';

  @override
  String get profileShared => '擴充功能、下載內容和應用程式設定由這台裝置上的所有人共用。';

  @override
  String get profilePinIsALock => 'PIN 碼可防止他人開啟個人檔案，但不會加密任何內容。';

  @override
  String get profileFaceSmile => '微笑';

  @override
  String get profileFaceLaugh => '大笑';

  @override
  String get profileFaceShades => '太陽眼鏡';

  @override
  String get profileFaceSurprise => '驚訝';

  @override
  String get profileFaceSquint => '瞇眼笑';

  @override
  String get profileFaceWink => '眨眼';

  @override
  String get profileFaceSleep => '睡覺';

  @override
  String get profileFaceTongue => '吐舌頭';

  @override
  String get backupAndSync => '備份與同步';

  @override
  String get backupAndSyncLine => '將資料儲存到檔案，或從檔案恢復';

  @override
  String get backupAndSyncLineBoth => '將資料同步到所有裝置，或儲存到檔案';

  @override
  String get backup => '備份';

  @override
  String get backupSave => '儲存備份';

  @override
  String get backupSaveLine => '觀看紀錄、收藏、擴充功能和設定都在一個檔案中';

  @override
  String get backupRestoreFrom => '從檔案恢復';

  @override
  String get backupRestoreFromLine => '恢復前可先查看其中的內容';

  @override
  String get backupUndo => '復原上次的恢復操作';

  @override
  String get backupUndoLine => '關閉 SkyStream 之前可以復原';

  @override
  String get backupProtect => '以密碼保護';

  @override
  String get backupOpenNote =>
      '任何拿到此檔案的人都能讀取內容。因此，您的登入資訊、API 金鑰、附加元件網址和擴充功能儲存的資料都不會寫入檔案。';

  @override
  String get backupSealedNote => '所有內容都會寫入檔案，包括您的登入資訊。沒有密碼，任何人都無法開啟。密碼無法重設。';

  @override
  String get backupPasswordAgain => '再次輸入密碼';

  @override
  String backupPasswordShort(int count) {
    return '至少 $count 個字元';
  }

  @override
  String get backupPasswordDiffers => '兩次輸入的密碼不一致';

  @override
  String get backupNobody => '請勾選個人檔案';

  @override
  String get backupSaveShort => '有登入資訊或金鑰無法讀取，因此檔案中缺少這些內容。';

  @override
  String get backupSaved => '已儲存備份';

  @override
  String get backupSaveFailed => '無法儲存備份';

  @override
  String backupNoneFound(String folder) {
    return '$folder 中沒有 SkyStream 看得到的備份';
  }

  @override
  String get backupOtherFile => '選擇其他檔案';

  @override
  String get backupNoWindow => '這台裝置沒有可用來選擇檔案的視窗。';

  @override
  String get backupNotOne => '此檔案不是 SkyStream 備份。';

  @override
  String get backupNewer => '此備份來自較新版本的 SkyStream。請先更新應用程式。';

  @override
  String get backupDamaged => '此備份已損毀或不完整。';

  @override
  String get backupTooLarge => '大小超過備份的上限。';

  @override
  String get backupOpenHelp => '此備份受密碼保護。請輸入儲存時使用的密碼。';

  @override
  String get backupOpen => '開啟備份';

  @override
  String get backupWrongPassword => '這不是此備份的密碼';

  @override
  String get backupRestore => '恢復';

  @override
  String backupFrom(String system, String date) {
    return '來自 $system 的 SkyStream 備份，$date';
  }

  @override
  String backupFromDate(String date) {
    return 'SkyStream 備份，$date';
  }

  @override
  String get backupTrust => '請只恢復您自己建立或信任的備份。';

  @override
  String get backupHistory => '觀看紀錄和已觀看標記';

  @override
  String backupTitles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 部作品',
    );
    return '$_temp0';
  }

  @override
  String backupEpisodes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 集',
    );
    return '$_temp0';
  }

  @override
  String backupRepositories(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 個儲存庫',
    );
    return '$_temp0';
  }

  @override
  String get backupSettingsHold => '播放器、字幕、網路等';

  @override
  String get backupAccountsHold => '登入資訊、密碼和 API 金鑰';

  @override
  String get backupAccountsNone => '只包含在有密碼的備份中';

  @override
  String get backupNone => '此備份中沒有';

  @override
  String get backupHere => '這台裝置上現有的內容';

  @override
  String get backupKeep => '保留並加入';

  @override
  String get backupKeepNote => '這台裝置上的所有內容都會保留。兩邊都有的內容，以較新的為準。';

  @override
  String get backupReplace => '取代';

  @override
  String get backupNotWhole => '此檔案有部分內容遺失或無法讀取，因此只能加到現有內容中，不會取代任何內容。';

  @override
  String get backupReplaceNote => '勾選的部分會變得和備份中完全一樣。其中備份沒有的內容，會從這台裝置刪除。';

  @override
  String get backupReplaceTitle => '取代這台裝置上的內容？';

  @override
  String get backupCanUndo => '關閉 SkyStream 之前可以復原。';

  @override
  String get backupRestored => '已恢復備份';

  @override
  String backupAdded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已加入 $count 項',
    );
    return '$_temp0';
  }

  @override
  String backupChanged(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已變更 $count 項',
    );
    return '$_temp0';
  }

  @override
  String backupRemoved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已刪除 $count 項',
    );
    return '$_temp0';
  }

  @override
  String get backupNothingNew => '所有內容原本就在這台裝置上。';

  @override
  String backupUnread(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '有 $count 項無法讀取。',
    );
    return '$_temp0';
  }

  @override
  String backupAddonsByHand(String names) {
    return '請自行再次新增下列儲存庫和附加元件，檔案中沒有它們的網址：$names';
  }

  @override
  String get backupStartsAnew => 'SkyStream 現在會重新啟動，讓登入資訊生效。';

  @override
  String get backupRestoreFailed => '部分內容未能恢復。請重試，或到「備份與同步」復原這次的變更。';

  @override
  String get backupUndoTitle => '復原上次的恢復操作？';

  @override
  String get backupUndoBody =>
      '由備份加入或變更的內容會回到恢復前的狀態。您在恢復之後所做的變更會保留。已安裝的擴充功能也會保留。';

  @override
  String get backupUndoKeepsAccounts => '您的登入資訊會維持現狀，因為恢復前未能全部讀取。';

  @override
  String get backupUndone => '已復原恢復操作';

  @override
  String get collections => '片單';

  @override
  String get collectionsAllBookmarks => '全部收藏';

  @override
  String get collectionNew => '新增片單';

  @override
  String get collectionAdd => '加入片單';

  @override
  String collectionTitles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 部作品',
      zero: '還沒有作品',
    );
    return '$_temp0';
  }

  @override
  String get collectionName => '名稱';

  @override
  String collectionNameFault(int count) {
    return '請輸入名稱，最多 $count 個字元。';
  }

  @override
  String get collectionRename => '重新命名';

  @override
  String get collectionChangeOrder => '變更順序';

  @override
  String get collectionOrderByRemote => '按 OK 選取作品，用方向鍵移動，再按 OK 放下。';

  @override
  String get fieldPressOk => '按 OK 開始輸入';

  @override
  String get collectionOrderByHand => '拖曳作品，排成您喜歡的順序。';

  @override
  String collectionPlace(int number, int count) {
    return '$number/$count';
  }

  @override
  String collectionDeleteAsk(String name) {
    return '刪除片單「$name」？';
  }

  @override
  String get collectionDeleteKeeps => '其中的作品會保留在您的收藏中。';

  @override
  String get collectionTakeOut => '從此片單移除';

  @override
  String collectionAdded(String name) {
    return '已加入「$name」';
  }

  @override
  String collectionTakenOut(String name) {
    return '已從「$name」移除';
  }

  @override
  String get collectionEmpty => '若要加入作品，請在作品的選單中選擇「加入片單」。';

  @override
  String get sync => '同步';

  @override
  String get syncLine => '觀看紀錄、收藏、已觀看標記、擴充功能和設定。資料離開這台裝置前會先加密。';

  @override
  String get syncLater => '目前無法連線至伺服器。應用程式會自動重試。';

  @override
  String get syncWaiting => '已連線。請在您的另一台裝置上也開啟 SkyStream，這樣那裡的資料才能同步過來。';

  @override
  String get syncGone =>
      '同步已結束：可能是在另一台裝置上結束的，也可能是因為這台裝置長時間未使用。這台裝置上的內容會保留。如要繼續，請重新開啟同步或輸入代碼。';

  @override
  String get syncTooOld => '另一台裝置上的 SkyStream 版本較新。請更新這台裝置上的 SkyStream，才能繼續同步。';

  @override
  String get syncStuck => '同步無法繼續：這台裝置的密碼庫已鎖定，或裝置空間已滿。應用程式會自動重試。';

  @override
  String get syncHeld => '同步已暫停，因為 SkyStream 先前未能正常啟動。請關閉應用程式並重新開啟，然後再試一次。';

  @override
  String get syncNotKept => '這台裝置無法儲存同步金鑰。裝置的密碼庫可能已鎖定：請將其解鎖，或重新啟動裝置，然後再試一次。';

  @override
  String get syncKeyUnprotected =>
      '這台裝置的安全保管區無法存放 SkyStream 的同步金鑰，因此金鑰會存放在應用程式自己的設定檔中。能讀取該檔案的人或程式（在 Mac 上，其他程式也可以讀取）都可以查看和變更您的裝置共用的內容。';

  @override
  String get syncYourDevices => '您的裝置';

  @override
  String syncSynced(String when) {
    return '$when同步';
  }

  @override
  String get syncThisDevice => '這台裝置';

  @override
  String get syncPhone => '手機';

  @override
  String get syncTablet => '平板電腦';

  @override
  String get syncTv => '電視';

  @override
  String get syncComputer => '電腦';

  @override
  String get syncAdd => '新增裝置';

  @override
  String get syncAddLine => '顯示可供掃描或輸入的代碼';

  @override
  String get syncPicture => 'QR Code，旁邊有相同的代碼';

  @override
  String get syncScan => '用另一台裝置掃描此 QR Code';

  @override
  String syncOrType(String settings, String page, String enter) {
    return '或在那台裝置上前往「$settings › $page › $enter」，並輸入此代碼：';
  }

  @override
  String get syncOnce => '10 分鐘內有效，僅能使用一次';

  @override
  String get syncRanOut => '此代碼已過期。';

  @override
  String syncCame(String name) {
    return '$name 已連線';
  }

  @override
  String get syncEnter => '輸入代碼';

  @override
  String get syncEnterLine => '來自存有您資料的裝置';

  @override
  String syncEnterHelp(String settings, String page, String add) {
    return '在存有您資料的裝置上，前往「$settings › $page › $add」，然後在這裡輸入該裝置顯示的代碼。';
  }

  @override
  String get syncConnecting => '正在連線…可能需要幾秒鐘。';

  @override
  String get syncCodeShort => '代碼由 12 位英文字母和數字組成';

  @override
  String get syncCodeWrong => '此代碼無效或已失效。每個代碼僅能使用一次，有效時間為 10 分鐘：請在另一台裝置上顯示新代碼。';

  @override
  String get syncTooMany => '來自您網路的嘗試次數過多。請等候 1 小時，然後再試一次。';

  @override
  String get syncTooManyToday => '今天來自您網路的嘗試次數過多。請明天再試。';

  @override
  String get syncFull => '伺服器目前沒有空間容納新裝置。請改天再試。';

  @override
  String get syncUnreachable => '無法連線至伺服器。請檢查網路連線，或稍後再試。沒有變更任何內容。';

  @override
  String get syncAskTitle => '要與此代碼對應的裝置共用資料嗎？';

  @override
  String get syncAskShared =>
      '從現在起，這台裝置與此代碼對應的裝置會互相共用觀看紀錄、收藏、已觀看標記、個人檔案、擴充功能和設定。';

  @override
  String get syncAskHistories => '這台裝置上的觀看紀錄會與那些裝置上的觀看紀錄合併，合併後無法再分開。';

  @override
  String syncAskProfile(String name) {
    return '個人檔案「$name」會與那些裝置上的第一個個人檔案合而為一。兩者的觀看紀錄會合併，合併後無法再分開。';
  }

  @override
  String get syncAskStays => '登入資訊、金鑰、密碼和下載內容只會留在這台裝置上。';

  @override
  String get syncAskOwn =>
      '只有當此代碼顯示在您自己的裝置上，而且該裝置就在您面前時，才可以繼續。如果代碼是別人傳給您的，對方就能看到您觀看的內容，還能加以變更，而且對方的擴充功能會裝到這台裝置上。';

  @override
  String get syncConnect => '連線';

  @override
  String get syncJoined => '已連線。您其他裝置上的內容會在背景同步過來。';

  @override
  String get syncAlready => '這台裝置已在同步';

  @override
  String syncAlreadyLine(String sync) {
    return '如要將這台裝置與其他裝置連線，請先在這裡關閉「$sync」。';
  }

  @override
  String get syncOffTitle => '要關閉同步嗎？';

  @override
  String get syncOffLine =>
      '這台裝置上的內容會保留在這裡，其他裝置會在沒有這台裝置的情況下繼續同步。您也可以在所有裝置上結束同步：屆時伺服器上保存的資料會被刪除。';

  @override
  String get syncOffHere => '僅限這台裝置';

  @override
  String get syncOffAll => '所有裝置';

  @override
  String get syncAddons => '需手動新增';

  @override
  String syncAddonsBody(String page, String names) {
    return '它們的網址可能包含個人金鑰，因此不會同步。請在「$page」中新增：$names';
  }

  @override
  String get backupOthersToo => '您與這台裝置同步的其他裝置也會跟著變更。';

  @override
  String backupSyncIsEasier(String sync) {
    return '如要將資料移到另一台裝置，使用「$sync」更方便：不需要檔案。';
  }

  @override
  String get settingsResetEndsSync => '這台裝置上的同步會結束。您的其他裝置會保留已有的內容。';

  @override
  String get backupUndoConfirm => '復原恢復操作';

  @override
  String get discordStatus => 'Discord 狀態';

  @override
  String get discordStatusLine => '向 Discord 好友顯示您正在觀看的內容';

  @override
  String get forYou => '為您推薦';

  @override
  String get forYouLine => '首頁區塊，依據您的觀看紀錄和收藏推薦';

  @override
  String get notInterested => '不感興趣';

  @override
  String accountPageHelpOpen(String service) {
    return '請開啟 $service 的頁面並授權 SkyStream。';
  }

  @override
  String get accountPageHelpTv => '請用手機掃描 QR Code，或在任何裝置上前往該網址，然後授權 SkyStream。';

  @override
  String accountPageNoBrowser(String address) {
    return '無法開啟瀏覽器。請在任何裝置上前往 $address。';
  }

  @override
  String get accountTmdbKeeps => '您的待看清單和評分會保留在 TMDB 上。';

  @override
  String get tmdbWatchlist => 'TMDB 待看清單';

  @override
  String get tmdbWatchlistAdd => '加入 TMDB 待看清單';

  @override
  String get tmdbWatchlistRemove => '從 TMDB 待看清單移除';

  @override
  String get tmdbWatchlistEmpty => '若要加入作品，請在作品的選單中選擇「加入 TMDB 待看清單」。';

  @override
  String get tmdbRate => '在 TMDB 上評分';

  @override
  String get tmdbRatingRemove => '移除評分';

  @override
  String get tmdbRatingRemoved => '已移除評分';

  @override
  String tmdbStars(int count) {
    return '$count 星，滿分 10 星';
  }

  @override
  String get debridServiceNames => 'Real-Debrid、AllDebrid、TorBox';

  @override
  String get importNewsDone => '現在全部都在了';

  @override
  String get importNewsNotThisTime => '這次也沒有成功';

  @override
  String get importNewsStartsAnew => 'SkyStream 現在會重新啟動，以顯示移轉過來的內容。';

  @override
  String get titleOfflineSaved => '離線 · 顯示您的下載內容';

  @override
  String get server => '伺服器';

  @override
  String get serverLineOurs => '同步和觀影派對使用 SkyStream 的伺服器';

  @override
  String serverLineOwn(String server) {
    return '同步和觀影派對使用 $server';
  }

  @override
  String get serverLineNone => '用於同步和觀影派對：您自己的伺服器';

  @override
  String get serverHelp =>
      'SkyStream 會先將所有內容加密，再從這台裝置送出。如果不想使用 SkyStream 的伺服器，您可以免費架設自己的伺服器。';

  @override
  String get serverGuide => '如何架設';

  @override
  String get serverUse => '使用此伺服器';

  @override
  String get serverUseOurs => '使用 SkyStream 的伺服器';

  @override
  String get serverWantsHttps => '在家用網路之外，位址必須以 https:// 開頭。';

  @override
  String get serverNotReached => '伺服器沒有回應。請檢查位址和網路連線。';

  @override
  String get serverOther => '此位址上有內容，但不是供 SkyStream 使用的伺服器。';

  @override
  String get serverUnready => '此伺服器尚未完全設定好，或版本太舊。請在電腦上重新執行它的安裝程式。';

  @override
  String get serverMoveTitle => '要離開這台裝置目前的同步嗎？';

  @override
  String get serverMoveBody =>
      '這台裝置會透過另一個伺服器開始新的同步，裝置上的內容會保留。您的其他裝置會在沒有這台裝置的情況下繼續一起同步。之後請將它們加入新的同步。';

  @override
  String syncAskServer(String server) {
    return '其他裝置透過伺服器 $server 同步，而不是 SkyStream 的伺服器。這台裝置之後也會使用該伺服器，包括用於觀影派對。';
  }

  @override
  String get syncAskServerOurs =>
      '其他裝置透過 SkyStream 的伺服器同步。這台裝置之後會重新使用它，包括用於觀影派對。';

  @override
  String syncOtherServer(String server) {
    return '如果您的另一台裝置使用其他伺服器，請先在這裡的「$server」中選擇同一個。';
  }

  @override
  String syncAddServer(String row, String server) {
    return '如果要手動輸入代碼，請先在那台裝置的「$row」中輸入此伺服器：$server';
  }

  @override
  String partyAskTitle(String server) {
    return '要連線至 $server 嗎？';
  }

  @override
  String get partyAskBody =>
      '這個觀影派對不在 SkyStream 的伺服器上，而是在某人自行運作的伺服器上。運作者能看到您的網路位址以及您何時在場，但看不到片名、名字或訊息。只有在您知道是誰邀請您時才繼續。';

  @override
  String partyOn(String server) {
    return '這個觀影派對在伺服器 $server 上。';
  }

  @override
  String get partyInviteLine => '將邀請傳送給其他人，或讓他們掃描圖片。只有邀請碼是不夠的。';

  @override
  String get partyInviteCopy => '複製邀請';

  @override
  String partyInvitationLink(String title, String link) {
    return '來 SkyStream 跟我一起看 $title 吧。開啟此連結，或在 SkyStream 中開啟「設定」，選擇「使用邀請碼加入」，然後將它貼到那裡：$link';
  }

  @override
  String get partyPasteInvitation => '如果派對在單獨的伺服器上，請將整個邀請貼到這裡。';

  @override
  String get partyTryOurs => '在 SkyStream 的伺服器上尋找';

  @override
  String get titleDownloadOnMobileData => '您目前使用行動數據。';
}
