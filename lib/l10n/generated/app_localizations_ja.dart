// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Japanese (`ja`).
class AppLocalizationsJa extends AppLocalizations {
  AppLocalizationsJa([String locale = 'ja']) : super(locale);

  @override
  String get appTitle => 'SkyStream';

  @override
  String get languageName => '日本語';

  @override
  String get home => 'ホーム';

  @override
  String get search => '検索';

  @override
  String get explore => '探索';

  @override
  String get exploreAnime => 'アニメを探す';

  @override
  String get library => 'ライブラリ';

  @override
  String get settings => '設定';

  @override
  String get extensions => '拡張機能';

  @override
  String get retry => '再試行';

  @override
  String get factoryReset => '完全リセット';

  @override
  String get startupError => '起動エラー';

  @override
  String get general => '全般';

  @override
  String get recordWatchHistory => '視聴履歴を記録する';

  @override
  String get fullScreenMode => '全画面';

  @override
  String get defaultHomeScreen => 'デフォルトのホーム画面';

  @override
  String get player => 'プレイヤー';

  @override
  String get defaultPlayer => 'デフォルトのプレイヤー';

  @override
  String get leftGesture => '左側のジェスチャー';

  @override
  String get rightGesture => '右側のジェスチャー';

  @override
  String get doubleTapToSeek => 'ダブルタップでスキップ';

  @override
  String get swipeToSeek => 'スワイプでスキップ';

  @override
  String get seekDuration => 'スキップ秒数';

  @override
  String get defaultResizeMode => 'デフォルトの画面モード';

  @override
  String get hardwareDecoding => 'ハードウェア・デコーディング';

  @override
  String get network => 'ネットワーク';

  @override
  String get dnsOverHttps => 'DNS over HTTPS（DoH）';

  @override
  String get dohProvider => 'DoH プロバイダー';

  @override
  String get githubProxy => 'GitHub プロキシ';

  @override
  String get githubProxySubtitle =>
      '拡張機能のダウンロードを jsDelivr 経由にして ISP のブロックを回避します。';

  @override
  String get manageExtensions => '拡張機能の管理';

  @override
  String get resetDataKeepExtensions => 'データをリセット（拡張機能は保持）';

  @override
  String get developer => '開発者';

  @override
  String get developerOptions => '開発者向けオプション';

  @override
  String get about => 'アプリについて';

  @override
  String get version => 'バージョン';

  @override
  String get openSourceLicences => 'オープンソースライセンス';

  @override
  String get openSourceLicencesSubtitle =>
      'SkyStream は GNU GPL v3 のもとで提供されるフリーソフトウェアです';

  @override
  String get appLegalese =>
      'Copyright © 2025–2026 SkyStream contributors.\nSkyStream はフリーソフトウェアです。GNU General Public License バージョン 3 の条件に従って、再配布および改変できます。いかなる保証もありません。ソースコードは github.com/akashdh11/skystream にあります。';

  @override
  String get enabled => '有効';

  @override
  String get disabled => '無効';

  @override
  String get discord => 'Discord';

  @override
  String get discordSubtitle => 'サーバーに参加する';

  @override
  String get telegram => 'Telegram';

  @override
  String get telegramSubtitle => 'チャンネルに参加する';

  @override
  String developedBy(String name) {
    return '$name によって開発されました';
  }

  @override
  String get system => 'システム';

  @override
  String get dark => 'ダーク';

  @override
  String get light => 'ライト';

  @override
  String get later => '後で';

  @override
  String get updateNow => '今すぐアップデート';

  @override
  String get save => '保存';

  @override
  String get cancel => 'キャンセル';

  @override
  String get close => '閉じる';

  @override
  String get delete => '削除';

  @override
  String get viewDetails => '詳細を表示';

  @override
  String get clearAll => 'すべてクリア';

  @override
  String get all => 'すべて';

  @override
  String get none => 'なし';

  @override
  String get confirmDownload => 'ダウンロードの確認';

  @override
  String get downloadNow => '今すぐダウンロード';

  @override
  String get downloadUnavailable => 'ダウンロード不可';

  @override
  String get selectAnotherSource => '別のソースを選択';

  @override
  String get watchHistoryCleared => '視聴履歴をクリアしました';

  @override
  String get downloadingUpdate => 'アップデートをダウンロード中…';

  @override
  String updateAvailableTag(String tag) {
    return 'アップデートがあります: $tag';
  }

  @override
  String get selectProviderToStart => '開始するにはプロバイダーを選択してください';

  @override
  String get continueWatching => '続きから見る';

  @override
  String get noInternetConnection => 'インターネットに接続されていません';

  @override
  String get goToDownloads => 'ダウンロード一覧へ';

  @override
  String get selectProvider => 'プロバイダーを選択';

  @override
  String get searchHint => '映画、ドラマを検索…';

  @override
  String get recentSearches => '最近の検索';

  @override
  String removeFromSearchHistory(String query) {
    return '「$query」を検索履歴から削除';
  }

  @override
  String get noResultsFound => '結果が見つかりませんでした。';

  @override
  String get popularMovies => '人気の映画';

  @override
  String get popularTVShows => '人気のドラマ';

  @override
  String get newMovies => '新作映画';

  @override
  String get newTVShows => '新作ドラマ';

  @override
  String get featuredMovies => '注目の映画';

  @override
  String get featuredTVShows => '注目のドラマ';

  @override
  String get downloads => 'ダウンロード';

  @override
  String get bookmarks => 'ブックマーク';

  @override
  String get noDownloadsYet => 'ダウンロードはありません';

  @override
  String get deleteAll => 'すべて削除';

  @override
  String get completed => '完了';

  @override
  String get statusFinished => '完了';

  @override
  String get statusFailed => '失敗';

  @override
  String get statusCanceled => 'キャンセル済み';

  @override
  String get statusPaused => '一時停止';

  @override
  String get language => '言語';

  @override
  String get english => '英語';

  @override
  String get hindi => 'ヒンディー語';

  @override
  String get kannada => 'カンナダ語';

  @override
  String get unknown => '不明';

  @override
  String get on => 'オン';

  @override
  String get off => 'オフ';

  @override
  String get resetDataSubtitle => '設定、ブックマーク、履歴をクリア（拡張機能は保持）';

  @override
  String get factoryResetSubtitle => 'すべてのデータ、設定、拡張機能を削除';

  @override
  String get developerOptionsSubtitle => 'デバッグツールとローカル再生';

  @override
  String get loading => '読み込み中…';

  @override
  String get sec => '秒';

  @override
  String get min => '分';

  @override
  String playerRewindSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count秒戻る',
    );
    return '$_temp0';
  }

  @override
  String playerForwardSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count秒進む',
    );
    return '$_temp0';
  }

  @override
  String get builtInPlayer => '内蔵プレイヤー';

  @override
  String get customNotSet => 'カスタム（未設定）';

  @override
  String get left => '左';

  @override
  String get right => '右';

  @override
  String size(int size) {
    return 'サイズ: $size';
  }

  @override
  String get background => '背景';

  @override
  String get customDohUrlLabel => 'カスタム DoH URL';

  @override
  String get enterCustomDohUrl => '独自の DoH URL を入力してください';

  @override
  String get resetDataDialogTitle => 'データをリセットしますか？';

  @override
  String get resetDataDialogContent =>
      '設定、ブックマーク、履歴がクリアされます。インストール済みの拡張機能は削除されません。';

  @override
  String get factoryResetDialogTitle => '完全リセットしますか？';

  @override
  String get factoryResetDialogContent =>
      'ブックマーク、履歴、設定、すべての拡張機能など、すべてのデータが削除されます。この操作は元に戻せません。';

  @override
  String get synopsis => 'あらすじ';

  @override
  String get noDescription => '説明はありません。';

  @override
  String get videoAlreadyDownloadedPrompt => 'この動画はすでにダウンロードされています。どうしますか？';

  @override
  String get playNow => '今すぐ再生';

  @override
  String get upNext => '次のエピソード';

  @override
  String get no => 'いいえ';

  @override
  String get downloadPaused => 'ダウンロードを一時停止しました';

  @override
  String get downloading => 'ダウンロード中';

  @override
  String get speed => '速度';

  @override
  String get remaining => '残り';

  @override
  String get resume => '再開';

  @override
  String get pause => '一時停止';

  @override
  String get subtitles => '字幕';

  @override
  String get options => 'オプション';

  @override
  String get noSubtitlesFound => '字幕トラックが見つかりませんでした';

  @override
  String get playbackSpeed => '再生速度';

  @override
  String get resetDelay => '遅延をリセット';

  @override
  String get resetToDefault => 'デフォルトに戻す';

  @override
  String get fontSize => '文字サイズ';

  @override
  String get textColor => '文字色';

  @override
  String get backgroundColor => '背景色';

  @override
  String get searchSubtitleNameHint => '字幕名を入力…';

  @override
  String removeRepoConfirm(String repoName) {
    return '$repoName を削除しますか？';
  }

  @override
  String get addRepository => 'リポジトリの追加';

  @override
  String get installed => 'インストール済み';

  @override
  String get repositories => 'リポジトリ';

  @override
  String get install => 'インストール';

  @override
  String installFromThisRepositoryTitle(String pluginName) {
    return '$pluginName をこのリポジトリからインストールしますか？';
  }

  @override
  String installFromThisRepositoryMessage(
    String source,
    String version,
    String repoName,
  ) {
    return '現在の拡張機能は $source からインストールしたものです。代わりに $repoName のバージョン $version をインストールします。以後の更新は $repoName からのみ取得します。';
  }

  @override
  String get error => 'エラー';

  @override
  String get ok => 'OK';

  @override
  String get movies => '映画';

  @override
  String get series => 'シリーズ';

  @override
  String get anime => 'アニメ';

  @override
  String get liveStreams => 'ライブ TV';

  @override
  String get debug => 'デバッグ';

  @override
  String get startOver => '最初からやり直す';

  @override
  String get goBack => '戻る';

  @override
  String get restartApp => 'アプリを再起動';

  @override
  String get resolving => '解決中…';

  @override
  String get downloaded => 'ダウンロード済み';

  @override
  String get download => 'ダウンロード';

  @override
  String get streamUrl => 'ストリームURL';

  @override
  String get play => '再生';

  @override
  String pausedAt(String time) {
    return '$time で一時停止';
  }

  @override
  String get confirmClearHistory => '視聴履歴のすべての項目を削除してもよろしいですか？';

  @override
  String seasonWithNumber(Object number) {
    return 'シーズン $number';
  }

  @override
  String get starting => '開始中…';

  @override
  String percentWatched(int percent) {
    return '$percent% 視聴済み';
  }

  @override
  String get sub => '字幕';

  @override
  String get dub => '吹替';

  @override
  String playEpisode(String label, Object season, Object episode) {
    return '$label 第$season期 第$episode話';
  }

  @override
  String playEpisodeOnly(String label, int episode) {
    return '$label E$episode';
  }

  @override
  String get debugTools => 'デバッグツール';

  @override
  String get playLocalVideo => 'ローカル動画ファイルを再生';

  @override
  String get playLocalVideoSubtitle => 'デバイス内の動画を再生';

  @override
  String get streamUrlSubtitle => 'ネットワークURLから再生';

  @override
  String get streamTorrent => 'トレントをストリーム再生';

  @override
  String get streamTorrentSubtitle => '再生するトレントファイルを選択';

  @override
  String get enterVideoUrlHint => '動画URLを入力 (http, magnetなど)';

  @override
  String get networkStream => 'ネットワークストリーム';

  @override
  String removedFromHistory(String title) {
    return '履歴から「$title」を削除しました';
  }

  @override
  String get custom => 'カスタム';

  @override
  String get removeFromHistory => '履歴から削除';

  @override
  String get live => 'ライブ';

  @override
  String get volume => '音量';

  @override
  String get decrease => '下げる';

  @override
  String get increase => '上げる';

  @override
  String get brightness => '明るさ';

  @override
  String get fit => 'フィット';

  @override
  String get zoom => 'ズーム';

  @override
  String get stretch => 'ストレッチ';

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
    return '$playerName のソースを選択';
  }

  @override
  String get goToExtensions => '拡張機能へ移動';

  @override
  String get availableSources => '利用可能なソース';

  @override
  String get seasons => 'シーズン';

  @override
  String get episodes => 'エピソード';

  @override
  String get selectSourceToPlay => '「利用可能なソース」から再生するソースを選んでください。';

  @override
  String episodeCountOnly(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString エピソード',
    );
    return '$_temp0';
  }

  @override
  String get noEpisodesFound => 'エピソードが見つかりませんでした';

  @override
  String get local => 'ローカル';

  @override
  String get remote => 'リモート';

  @override
  String get torrent => 'トレント';

  @override
  String get unlock => 'アンロック';

  @override
  String get lock => 'ロック';

  @override
  String get sources => 'ソース';

  @override
  String get tracks => 'トラック';

  @override
  String get content => 'コンテンツ';

  @override
  String get stats => '統計情報';

  @override
  String get resize => 'リサイズ';

  @override
  String get next => '次へ';

  @override
  String get previous => '前へ';

  @override
  String get pip => 'PiP';

  @override
  String get rotate => '回転';

  @override
  String get windowed => 'ウィンドウ';

  @override
  String get fullscreen => '全画面';

  @override
  String get movieDetails => '映画の詳細';

  @override
  String get showDetails => 'シリーズの詳細';

  @override
  String get tagline => 'キャッチコピー';

  @override
  String get status => 'ステータス';

  @override
  String get releaseDate => '公開日';

  @override
  String get firstAirDate => '初回放送日';

  @override
  String get originalLanguage => '元の言語';

  @override
  String get originCountry => '製作国';

  @override
  String get budgetLabel => '予算';

  @override
  String get revenueLabel => '興行収入';

  @override
  String get paused => '停止中';

  @override
  String get watched => '視聴済み';

  @override
  String get watching => '視聴中';

  @override
  String get lastWatched => '最後に視聴';

  @override
  String get movie => '映画';

  @override
  String get director => '監督';

  @override
  String get creator => 'クリエイター';

  @override
  String get showMore => '続きを読む';

  @override
  String get showLess => '折りたたむ';

  @override
  String get viewAll => 'すべて表示';

  @override
  String get serverError => 'サーバエラー。後でやり直してください。';

  @override
  String get generalError => '問題が発生しました。';

  @override
  String get skip => 'スキップ';

  @override
  String get skipIntro => 'オープニングをスキップ';

  @override
  String get skipOutro => 'エンディングをスキップ';

  @override
  String get skipRecap => 'あらすじをスキップ';

  @override
  String get goLive => 'ライブへ移動';

  @override
  String get dismiss => '閉じる';

  @override
  String get trying => '試行中';

  @override
  String get failed => '失敗';

  @override
  String get selected => '選択済み';

  @override
  String get playing => '再生中';

  @override
  String get pending => '保留中';

  @override
  String get openSubtitles => 'OpenSubtitles';

  @override
  String get subDl => 'SubDL';

  @override
  String get subSource => 'SubSource';

  @override
  String get unmeteredQualityPreference => 'Wi-Fi・有線接続 画質設定';

  @override
  String get mobileQualityPreference => 'モバイルデータ通信 画質設定';

  @override
  String get anyNoPreference => '指定なし';

  @override
  String get accounts => 'アカウント';

  @override
  String get connectionFailed => '接続に失敗しました';

  @override
  String get username => 'ユーザー名';

  @override
  String get password => 'パスワード';

  @override
  String get apiKey => 'API キー';

  @override
  String get email => 'メールアドレス';

  @override
  String get openSubtitlesAuthSubtitle =>
      'より高い制限と広告なしの字幕を利用するには、アカウント情報を入力してください。';

  @override
  String get subDlAuthSubtitle =>
      'SubDL API キーを直接入力するか、以下のアカウント情報を使用して取得してください。';

  @override
  String get subSourceAuthSubtitle =>
      'SubSource は設定なしで使用できますが、信頼性を高めるために個人の API キーを追加できます。';

  @override
  String get qualityNotGuaranteed =>
      '画質は保証されません。ソースはこの設定に合わせて並べ替えられます。複数の画質があるソースは、この画質、またはこれより低く最も近い画質で再生されます。実際の再生は、プロバイダーが提供する内容によって異なります。';

  @override
  String get keepSourcesOriginalOrder => 'ソースの元の順序を維持する';

  @override
  String get openLink => 'リンクを開く';

  @override
  String get diagnostics => '診断';

  @override
  String get viewLogs => 'ログを表示';

  @override
  String get viewLogsSubtitle => 'アプリのアクティビティとエラーを表示';

  @override
  String get clearCache => '画像と動画のキャッシュをクリア';

  @override
  String get clearCacheSubtitle => 'キャッシュされた画像と動画が使っているストレージを解放します';

  @override
  String get clearCacheDialogTitle => 'キャッシュをクリアしますか？';

  @override
  String get clearCacheDialogContent =>
      'キャッシュされた画像と動画のファイルを削除します。ダウンロード、設定、履歴、拡張機能は残ります。';

  @override
  String get clearCacheNow => 'キャッシュをクリア';

  @override
  String get cacheCleared => 'キャッシュをクリアしました';

  @override
  String get calculating => '計算中…';

  @override
  String get playerControls => 'プレイヤーの操作ボタン';

  @override
  String get playerControlsSubtitle => 'プレイヤーの操作ボタンの表示/非表示';

  @override
  String get showPip => 'ピクチャーインピクチャーのボタン';

  @override
  String get showResize => 'リサイズボタン';

  @override
  String get showRotate => '回転ボタン';

  @override
  String get showPlaybackSpeed => '再生速度ボタン';

  @override
  String get showVolume => '音量ボタン';

  @override
  String get showEpisodeNavigation => '前/次のエピソードのボタン';

  @override
  String get playerNothingToPlay => '再生する動画がありません。';

  @override
  String playerCouldNotLoadSources(String error) {
    return 'ソースを読み込めませんでした：$error';
  }

  @override
  String get playerResolutionCancelled => 'キャンセルしました。';

  @override
  String get playerNoStreamsFound => 'ソースが見つかりませんでした。';

  @override
  String get playerDrmWidevine =>
      'このソースは Widevine DRM を使用しています。再生に必要なライセンスモジュールがこのプレイヤーにはありません。';

  @override
  String get playerDrmPlayReady =>
      'このソースは PlayReady DRM を使用しています。再生に必要なライセンスモジュールがこのプレイヤーにはありません。';

  @override
  String get playerDrmLicenceServer =>
      'このソースの再生にはライセンスサーバーの復号キーが必要ですが、使用できるキーを受け取れませんでした。';

  @override
  String get playerDrmUnknown => 'このソースは暗号化されていますが、使用できる復号キーがありません。';

  @override
  String playerPlaybackFailed(String error) {
    return '再生できませんでした：$error';
  }

  @override
  String playerNoSourcesPlayable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 件のソースはいずれも再生できませんでした。',
      one: '唯一のソースを再生できませんでした。',
    );
    return '$_temp0';
  }

  @override
  String playerNoSourcesPlayableWithReason(int count, String reason) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 件のソースはいずれも再生できませんでした：$reason',
      one: '唯一のソースを再生できませんでした：$reason',
    );
    return '$_temp0';
  }

  @override
  String get playerPreparingTorrent => 'トレントを準備中…';

  @override
  String playerTorrentPeers(
    int connected,
    int total,
    String speed,
    String loaded,
  ) {
    return 'ピア $connected/$total · $speed · $loaded 読み込み済み';
  }

  @override
  String get playerReasonTorrentNotPrepared => 'トレントを準備できませんでした';

  @override
  String get playerReasonNoPlayableAddress => 'ソースに再生できるアドレスがありません';

  @override
  String get playerReasonLiveFeedDropped => 'ライブ配信が繰り返し途切れました';

  @override
  String get playerReasonStreamEndedEarly => '動画が途中で終わりました';

  @override
  String get playerReasonPlaybackError => '再生エラー';

  @override
  String get playerReasonSourceStoppedResponding => 'ソースが応答しなくなりました';

  @override
  String get playerReasonSourceNeverStarted => 'ソースの再生が始まりませんでした';

  @override
  String get playerReasonNetworkDropped => 'ネットワーク接続が切れました';

  @override
  String get playerSourceReachable => '接続可';

  @override
  String get playerReasonStreamEndedBeforePlaying => '再生が始まる前に動画が終わりました';

  @override
  String playerFinished(String title) {
    return '「$title」を見終わりました';
  }

  @override
  String get playerReconnecting => '再接続中…';

  @override
  String get playerWaitingForNetwork => 'ネットワーク接続を待機中…';

  @override
  String get torrentStats => 'トレントの統計情報';

  @override
  String get original => '原寸';

  @override
  String playerTrackNumber(int id) {
    return 'トラック $id';
  }

  @override
  String get subtitleDelay => '字幕の遅延';

  @override
  String get playerSourceRestoredPrevious => '選択したソースを再生できなかったため、前のソースに戻しました。';

  @override
  String get playerTorrentFileNotReady => 'このファイルはまだ再生できません。';

  @override
  String get torrentFiles => 'トレント内のファイル';

  @override
  String get audio => '音声';

  @override
  String get noAudioTracksReported => '音声トラックがありません';

  @override
  String get loadSubtitleFile => '字幕ファイルを読み込む';

  @override
  String get searchSubtitlesOnline => 'オンラインで検索';

  @override
  String get subtitleLanguage => '字幕の言語';

  @override
  String subtitleSearchFailed(String error) {
    return '検索できませんでした：$error';
  }

  @override
  String get subtitleSearchPrompt => '字幕を探すには、タイトルで検索してください。';

  @override
  String get noSubtitlesFoundTryAnother =>
      '字幕が見つかりませんでした。別のタイトルや言語を試すか、接続を確認してください。';

  @override
  String get seedsPeers => 'シード / ピア';

  @override
  String get subtitleAppearanceNote =>
      '変更はすぐに反映されます。動画の再生中は、プレイヤーの「字幕」タブにある「字幕のスタイル」でも変更できます。';

  @override
  String get textSize => '文字サイズ';

  @override
  String get subtitleTextColour => '文字色';

  @override
  String get resetSubtitleAppearance => '字幕のスタイルをリセット';

  @override
  String get resetSubtitleAppearanceSubtitle => '白い文字、サイズ 22 に戻します';

  @override
  String get subtitlePreviewSample => '色は匂へど 散りぬるを';

  @override
  String get colorWhite => '白';

  @override
  String get colorYellow => '黄';

  @override
  String get colorCyan => 'シアン';

  @override
  String get colorGreen => '緑';

  @override
  String get colorMagenta => 'マゼンタ';

  @override
  String get colorRed => '赤';

  @override
  String get colorBlack => '黒';

  @override
  String get colorDarkGrey => 'ダークグレー';

  @override
  String get subtitleStyle => '字幕のスタイル';

  @override
  String get subtitleBackgroundOpacity => '背景の不透明度';

  @override
  String get subtitleOutline => '縁取り';

  @override
  String get subtitleOutlineNone => 'なし';

  @override
  String get subtitleOutlineThin => '細い';

  @override
  String get subtitleOutlineNormal => '標準';

  @override
  String get subtitleOutlineThick => '太い';

  @override
  String get subtitlePosition => '位置';

  @override
  String get subtitlePositionBottom => '下';

  @override
  String subtitlePositionRaised(int percent) {
    return '+$percent%';
  }

  @override
  String get subtitleBold => '太字';

  @override
  String get subtitleFont => 'フォント';

  @override
  String get subtitleFontDefault => 'デフォルト';

  @override
  String get subtitleFontSerif => 'セリフ体';

  @override
  String get subtitleFontMonospace => '等幅';

  @override
  String get subtitleTextOpacity => '文字の不透明度';

  @override
  String subtitlePercent(int percent) {
    return '$percent%';
  }

  @override
  String get subtitleEncoding => '文字コード';

  @override
  String get subtitleEncodingAuto => '自動';

  @override
  String get subtitleEncodingCentralEuropean => '中央ヨーロッパ言語';

  @override
  String get subtitleEncodingCyrillic => 'キリル文字';

  @override
  String get subtitleEncodingWestern => '西ヨーロッパ言語';

  @override
  String get subtitleEncodingGreek => 'ギリシャ語';

  @override
  String get subtitleEncodingTurkish => 'トルコ語';

  @override
  String get subtitleEncodingHebrew => 'ヘブライ語';

  @override
  String get subtitleEncodingArabic => 'アラビア語';

  @override
  String get subtitleEncodingBaltic => 'バルト言語';

  @override
  String get subtitleEncodingVietnamese => 'ベトナム語';

  @override
  String get stepperDecrease => '減らす';

  @override
  String get stepperIncrease => '増やす';

  @override
  String get playerNowPlaying => '再生中';

  @override
  String get playerQualityFilterDropped => '画質設定に合うソースがないため、すべてのソースを表示しています。';

  @override
  String playerSeeders(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'シーダー $count',
    );
    return '$_temp0';
  }

  @override
  String get playerFiles => 'ファイル';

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
    return '$count 分';
  }

  @override
  String get audioDelay => '音声の遅延';

  @override
  String get subtitleSearchTitleFallback =>
      '作品の ID では見つからなかったため、タイトルで検索した結果を表示しています。';

  @override
  String get subtitleSearchSeasonFallback =>
      'このエピソードの字幕は見つかりませんでした。シーズン全体の字幕を表示しているため、ファイル名のエピソード番号を確認してください。';

  @override
  String get sourcesSearching => 'スクレイパーを検索中…';

  @override
  String get sourcesEmptyFiltered => '現在のフィルターに合うソースはありません。';

  @override
  String get sourcesEmptyAllFailed =>
      'すべてのスクレイパーが失敗しました。接続を確認するか、スクレイパーを更新してください。';

  @override
  String sourcesEmptySomeFailed(int failed, int total) {
    return 'ソースが見つかりませんでした。スクレイパー $total 個のうち $failed 個が失敗しました。';
  }

  @override
  String get sourcesEmptyNothingFound => 'どのスクレイパーにもこのタイトルはありません。';

  @override
  String get subtitleDefault => 'デフォルトの字幕';

  @override
  String get subtitleDefaultAuto => '自動';

  @override
  String get subtitleDefaultAutoDetail =>
      'ソースが選んだ字幕で再生を始めます。設定した字幕の言語がソースにあれば、それを優先します。';

  @override
  String get subtitleDefaultOffDetail =>
      '字幕なしで再生を始めます。プレイヤーの「字幕」メニューから、いつでもオンにできます。';

  @override
  String get audioLanguage => '音声の言語';

  @override
  String get audioLanguageAuto => '自動';

  @override
  String get audioLanguageAutoDetail => 'ソースが選んだ音声で再生を始めます。';

  @override
  String get networkBuffer => 'ネットワークバッファ';

  @override
  String playerGettingLinks(String plugin) {
    return '$plugin からソースを取得中…';
  }

  @override
  String get playerSourceChecking => '確認中…';

  @override
  String get playerSourceOpening => '開いています…';

  @override
  String get playerSourceNotChecked => '未確認';

  @override
  String get playerReasonNoAnswer => 'リンクから応答がありません';

  @override
  String get playerSourceUnplayable => '再生不可';

  @override
  String get playerSourceCannotSeek => 'シーク不可';

  @override
  String get playerSourceNotVideo => '動画以外';

  @override
  String get nuvioPlugins => 'Nuvio プラグイン';

  @override
  String get stremioAddons => 'Stremio アドオン';

  @override
  String get addonSourcesSearchTooltip => 'ソース内を検索';

  @override
  String get addonSourcesCloseSearchTooltip => '検索を閉じる';

  @override
  String get addonSourcesSearchHint => 'アドオン、プロバイダー、画質…';

  @override
  String get cloudStream => 'CloudStream';

  @override
  String get searchTagSkyStream => 'SkyStream';

  @override
  String get searchTagStremio => 'Stremio';

  @override
  String get searchTagNuvio => 'Nuvio';

  @override
  String get cloudStreamExtensions => 'CloudStream 拡張機能';

  @override
  String get cloudStreamExtensionsSubtitle =>
      'CloudStream 拡張機能（.cs3）のインストールと管理';

  @override
  String get cloudStreamOn => 'インストール済みの拡張機能のプロバイダーが、ホーム、検索、プロバイダー一覧に表示されます。';

  @override
  String get cloudStreamOff =>
      '無効：CloudStream 拡張機能は読み込まれず、プロバイダーはどこにも表示されません。アンインストールはされません。';

  @override
  String cloudStreamUpdatesAvailable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 件のアップデートがあります',
    );
    return '$_temp0';
  }

  @override
  String get cloudStreamRemove => '削除';

  @override
  String cloudStreamProviders(String names) {
    return 'プロバイダー：$names';
  }

  @override
  String get cloudStreamUpdate => '更新';

  @override
  String cloudStreamUninstalled(String name) {
    return '$name を削除しました';
  }

  @override
  String get clearanceVerify => '認証';

  @override
  String checksCheckingAll(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count サイトで自動認証中…',
    );
    return '$_temp0';
  }

  @override
  String checksNeedYou(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count サイトで操作が必要',
    );
    return '$_temp0';
  }

  @override
  String checksCleared(int count) {
    return '$count サイト認証済み';
  }

  @override
  String checksChecking(int count) {
    return '$count サイト認証中';
  }

  @override
  String checksFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count サイトは認証できませんでした',
    );
    return '$_temp0';
  }

  @override
  String checksOpening(String site) {
    return '$site の認証画面を開いています…';
  }

  @override
  String get checksVerifyAll => 'すべて認証';

  @override
  String get checksShow => 'サイトを表示';

  @override
  String get checksHide => 'サイトを隠す';

  @override
  String get checkStateNeedsYou => '簡単な認証が必要です';

  @override
  String get checkStateCleared => '認証済み';

  @override
  String get checkStateSearchingAgain => '認証済み · 再検索中…';

  @override
  String get checkStateUnreachable => 'サイトに接続できませんでした';

  @override
  String get checkStateBlocked => 'サイトにブロックされました。VPN を使わずにお試しください';

  @override
  String checkStateSentElsewhere(String host) {
    return 'ブラウザが $host に転送されました。拡張機能の更新が必要な可能性があります';
  }

  @override
  String get checkStateStillNotCleared => 'まだ認証されていません';

  @override
  String get checkStateOutdated =>
      'このサイトの認証を行うには、Android System WebView を更新してください';

  @override
  String get checkStateTooOld => 'このデバイスのブラウザは古いため、このサイトの認証を行えません';

  @override
  String get checkStateIneffective =>
      '認証は完了しましたが、サイトがまだ SkyStream を拒否しています。数分後にもう一度お試しください。';

  @override
  String get checkStateKeepsAsking =>
      'このサイトは繰り返し認証を求めてきます。時間をおくか、VPN を使わずにお試しください。';

  @override
  String get checkUpdateWebView => '更新';

  @override
  String get checkAskAgain => '再び自動で開く';

  @override
  String get checkQuietNote => '自動では開きません';

  @override
  String checkMovedFrom(String site) {
    return '$site から移転';
  }

  @override
  String get checkCloudStreamExtension => 'CloudStream の拡張機能';

  @override
  String checkLineChecking(String site, int seconds) {
    return '$site で自動認証中… $seconds 秒';
  }

  @override
  String checkLineNeedsYou(String site) {
    return '$site で簡単な認証が必要です';
  }

  @override
  String get extensionSheetCantShow => 'この部分はまだ SkyStream で表示できません。';

  @override
  String get extensionSheetClose => '閉じる';

  @override
  String get extensionSheetForceClose => '強制終了';

  @override
  String get extensionSheetMore => 'その他';

  @override
  String extensionSheetError(String error) {
    return '拡張機能が処理できませんでした：$error';
  }

  @override
  String get extensionSheetFieldHint => 'ここに入力';

  @override
  String get extensionCopied => 'コピーしました';

  @override
  String get extensionOpenLink => 'リンクを開く';

  @override
  String get swipeAgainToBoost => '100% を超えるには、もう一度上にスワイプしてください';

  @override
  String get showStatusOngoing => '放送中';

  @override
  String get showStatusCompleted => '完結';

  @override
  String get comingSoon => '近日公開';

  @override
  String episodeAirsOn(String date) {
    return '$date放送';
  }

  @override
  String seasonNumberAndName(Object number, String name) {
    return 'シーズン$number：$name';
  }

  @override
  String castLine(String names) {
    return 'キャスト：$names';
  }

  @override
  String get actorRoleMain => 'メイン';

  @override
  String get actorRoleSupporting => 'サブ';

  @override
  String get actorRoleBackground => 'モブ';

  @override
  String get playerQuality => '画質';

  @override
  String get playerQualityAuto => '自動';

  @override
  String playerQualityAutoPlaying(String height) {
    return '自動 · $height';
  }

  @override
  String get networkBufferAuto => '自動（推奨）';

  @override
  String get networkBufferAutoHint => '動画ごとに、そのビットレートとこのデバイスのメモリに合わせてサイズを決めます。';

  @override
  String get devQoeLog => 'QoE ログ';

  @override
  String get devQoeLogSubtitle => '再生のタイミングをアプリのログに書き込みます';

  @override
  String get playerGoLive => 'ライブに戻る';

  @override
  String playerBehindLive(String time) {
    return 'ライブから $time 遅れ';
  }

  @override
  String devDisplayReadout(int width, int height, String ratio) {
    return 'ディスプレイ：$width × $height dp（$ratio×）';
  }

  @override
  String get windowMinimize => '最小化';

  @override
  String get windowMaximize => '最大化';

  @override
  String get windowRestore => '元のサイズに戻す';

  @override
  String get windowStayOnTop => '常に手前に表示';

  @override
  String get menuWindow => 'ウィンドウ';

  @override
  String get menuStayOnTop => '常に手前に表示';

  @override
  String get menuDisableStayOnTop => '「常に手前に表示」をオフにする';

  @override
  String get migrationTitle => 'ライブラリを更新しています';

  @override
  String get migrationBody =>
      'この処理はアップデート後に一度だけ行われます。履歴、ブックマーク、ダウンロード、設定は引き継がれます。';

  @override
  String migrationProgress(int step, int steps) {
    return 'ステップ $step/$steps';
  }

  @override
  String get migrationStalled => 'ライブラリの更新が 2 回続けて完了しませんでした。';

  @override
  String get storageNewerTitle => 'このライブラリは新しいバージョンの SkyStream のものです';

  @override
  String get storageNewerBody =>
      '開くには、最新の SkyStream をインストールしてください。このデバイスのデータは何も変更されていません。';

  @override
  String get safeStartNotice => '起動に 2 回失敗したため、拡張機能なしで SkyStream を起動しました。';

  @override
  String get extensionsOffThisLaunch =>
      'アプリが正常に起動しなかったため、今回は拡張機能を読み込んでいません。次回の起動時に再び読み込まれます。';

  @override
  String get checkForUpdates => '更新を確認';

  @override
  String get addAddon => 'アドオンを追加';

  @override
  String get switchOn => '有効にする';

  @override
  String get switchOff => '無効にする';

  @override
  String get catalogLastCheckFailed => '前回の確認に失敗しました';

  @override
  String get catalogErrorNotARepository => 'このアドレスはリポジトリではありません';

  @override
  String get catalogErrorUnreachable => 'アクセスできませんでした';

  @override
  String get catalogErrorNeedsPerson => 'サイトがロボット認証を求めています。サイトを開いて認証してください';

  @override
  String get catalogErrorTooLarge => 'サイズが大きすぎて読み込めません';

  @override
  String get catalogErrorBadArchive => 'ダウンロードしたプラグインは使用できません';

  @override
  String get catalogErrorIncompatible => 'このバージョンのアプリでは動作しません';

  @override
  String get catalogErrorAlreadyAdded => 'すでに追加されています';

  @override
  String get catalogErrorSystemOff => '先に CloudStream を有効にしてください';

  @override
  String get catalogErrorNotListed => 'リポジトリに掲載されなくなりました';

  @override
  String get catalogErrorNameClash => '2 つのスクレイパーのファイル名が重複しています';

  @override
  String get catalogErrorUnexpected => '問題が発生しました';

  @override
  String get repositoryGeneric => 'リポジトリ';

  @override
  String get addonGeneric => 'アドオン';

  @override
  String extensionsNewRepositoriesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '新しいリポジトリ $count 件',
    );
    return '$_temp0';
  }

  @override
  String get searchNoExtensions => '検索するには拡張機能を追加してください';

  @override
  String get searchSectionLoadFailed => '読み込めませんでした';

  @override
  String get extensionFailedTimeout => '時間内に応答がありませんでした';

  @override
  String get extensionFailedCheck => 'サイトがロボット認証を求めています';

  @override
  String get extensionFailedOffline => '接続できませんでした';

  @override
  String get extensionCutShort => '応答する前に停止しました';

  @override
  String get titleMissing => 'この作品の拡張機能がインストールされていないか、無効になっています';

  @override
  String get titleExtensionFailed => 'この作品の拡張機能を読み込めませんでした';

  @override
  String get titleWaiting => 'この作品の拡張機能の読み込みを待っています';

  @override
  String get titleNotDescribed => 'この作品の情報を提供できるアドオンがありませんでした';

  @override
  String get noStreamsFound => 'ソースが見つかりませんでした';

  @override
  String get checkingDebrid => 'Debrid を確認中…';

  @override
  String get titleNeedsTmdbKey => 'この作品には TMDB キーが必要です';

  @override
  String get titleTmdbKeyRefused => 'TMDB にキーを拒否されました';

  @override
  String get titleNoDetails => 'この作品の詳細情報はありません';

  @override
  String get titleNotLinked => 'このアニメは TMDB に関連付けられていないため、ソースを検索できません';

  @override
  String get gridEmpty => '表示する作品がありません';

  @override
  String get gridLoadFailed => 'この一覧を読み込めませんでした';

  @override
  String get gridMoreFailed => '続きを読み込めませんでした';

  @override
  String get gridUnavailable => 'この一覧は利用できません';

  @override
  String get chooseProvider => 'プロバイダーを選択';

  @override
  String get homeFirstRunTitle => '視聴を始めるには、プロバイダーを追加してください';

  @override
  String get homeFirstRunBody =>
      'SkyStream にコンテンツは含まれていません。追加したリポジトリのプロバイダーがコンテンツを提供します。';

  @override
  String get homeStepAddRepository => 'リポジトリを追加';

  @override
  String get homeStepInstallProvider => 'プロバイダーをインストール';

  @override
  String get homeSelectBody => 'ホームに表示するプロバイダーを選択するか、「拡張機能」からインストールしてください。';

  @override
  String get homeNothingTitle => 'ホームに表示する作品がありません';

  @override
  String get homeNothingBody =>
      'プロバイダーが表示されていません。プロバイダーを選択するか、「探索」で作品を探してください。';

  @override
  String get exploreTitles => '作品を探す';

  @override
  String homeUnavailableTitle(String provider) {
    return '$provider は利用できません';
  }

  @override
  String get homeUnavailableBody =>
      'プロバイダーが削除されたか、無効になっているか、読み込みに失敗した可能性があります。ホームでの選択はそのまま残ります。';

  @override
  String homeLoadFailedTitle(String provider) {
    return '$provider を読み込めませんでした';
  }

  @override
  String get youreOffline => 'オフラインです';

  @override
  String get wifiSignInTitle => 'この Wi-Fi はログインが必要です';

  @override
  String get wifiSignInBody => 'ログインするまで何も読み込めません。';

  @override
  String get wifiSignInOpen => 'Wi-Fi にログイン';

  @override
  String get wifiSignInNotOpened => 'ログインページを開けませんでした。デバイスの Wi-Fi 設定を開いてください。';

  @override
  String homeProviderEmpty(String provider) {
    return '$provider に表示する作品はありません';
  }

  @override
  String get homeOfflineSaved => 'オフライン · 前回の作品を表示中';

  @override
  String get homeUpdateFailedSaved => '読み込めませんでした · 前回の作品を表示中';

  @override
  String get homeOneProviderAtATime => 'ホームに表示できるプロバイダーは一度に 1 つです';

  @override
  String get homeShowNothing => 'ホームに何も表示しません';

  @override
  String get searchProviders => 'プロバイダーを検索';

  @override
  String get addToBookmarks => 'ブックマークに追加';

  @override
  String get removeFromBookmarks => 'ブックマークから削除';

  @override
  String get bookmarkAddFailed => 'ブックマークに追加できませんでした';

  @override
  String get moreOptions => 'その他のオプション';

  @override
  String get keyHintEnter => 'Enter';

  @override
  String get keyHintDelete => 'Del';

  @override
  String homeSlidePosition(int number, int count) {
    return '$number/$count';
  }

  @override
  String get homePauseSlideshow => 'スライドショーを一時停止';

  @override
  String get homePlaySlideshow => 'スライドショーを再生';

  @override
  String get homeMoreInfo => '詳細情報';

  @override
  String get viewDetailsAction => '詳細を表示';

  @override
  String get clearWatchHistoryTitle => '視聴履歴をクリアしますか？';

  @override
  String get clearWatchHistoryBody =>
      '視聴したすべての作品が「履歴」と「続きから見る」から削除されます。ブックマークとダウンロードは残ります。';

  @override
  String homeMinutesLeft(int minutes) {
    return '残り $minutes 分';
  }

  @override
  String get homeLiveChannel => 'ライブチャンネル';

  @override
  String get removeFromHistoryAction => '履歴から削除';

  @override
  String get removeFromTraktAction => 'Trakt から削除';

  @override
  String get syncedFromTrakt => 'Trakt から同期した作品';

  @override
  String removeFromTraktTitle(String title) {
    return '「$title」を Trakt から削除しますか？';
  }

  @override
  String get removeFromTraktBody =>
      'Trakt アカウントから視聴の進行状況が削除され、同期しているすべてのデバイスに反映されます。このデバイスの履歴は残ります。';

  @override
  String get syncedRemoveFailed => 'Trakt から削除できませんでした';

  @override
  String searchResultsFor(String query) {
    return '「$query」の検索結果';
  }

  @override
  String get searchScopeAll => '全プロバイダー';

  @override
  String searchOnlyProvider(String provider) {
    return '$provider のみ';
  }

  @override
  String get searchClearQuery => '検索をクリア';

  @override
  String get searchChipPending => '…';

  @override
  String get searchChipNone => '· なし';

  @override
  String get searchChipFailed => '失敗';

  @override
  String get searchChipFailedRetry => '失敗 · 再試行';

  @override
  String searchChipCutShortRetry(int count) {
    return '$count 件 · 再試行';
  }

  @override
  String searchChipLabelResults(String provider, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 件の結果',
    );
    return '$provider、$_temp0';
  }

  @override
  String searchChipLabelSearching(String provider) {
    return '$provider、検索中';
  }

  @override
  String searchChipLabelNone(String provider) {
    return '$provider、結果なし';
  }

  @override
  String searchChipLabelFailed(String provider) {
    return '$provider、検索できませんでした';
  }

  @override
  String searchChipLabelFailedRetry(String provider) {
    return '$provider、検索できませんでした。再試行';
  }

  @override
  String searchChipLabelCutShortRetry(String provider, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'これまでに $count 件の結果',
    );
    return '$provider、$_temp0。再試行';
  }

  @override
  String searchSectionResults(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 件',
    );
    return '$_temp0';
  }

  @override
  String get searchTypeLive => 'ライブ';

  @override
  String searchHitCaption(String type, String year) {
    return '$type · $year';
  }

  @override
  String get searchIdleTitle => 'プロバイダーで作品を検索';

  @override
  String searchNoResultsFor(String query) {
    return '「$query」の検索結果はありません';
  }

  @override
  String get searchAllProviders => '全プロバイダーで検索';

  @override
  String get searchFailedTitle => '検索できませんでした';

  @override
  String get searchSuggestions => '候補';

  @override
  String get searchClearRecents => 'クリア';

  @override
  String get searchClearRecentsTitle => '最近の検索をクリアしますか？';

  @override
  String get searchClearRecentsBody => '「検索」だけでなく、「探索」での検索からもクリアされます。';

  @override
  String searchFillSuggestion(String title) {
    return '「$title」を検索欄に入力';
  }

  @override
  String get clearRecentSearches => '最近の検索をクリア';

  @override
  String get searchBackClears => '「戻る」で検索をクリア';

  @override
  String get letterGridSpace => '空白';

  @override
  String get letterGridBackspace => '1 文字削除';

  @override
  String get letterGridKeyboard => 'システムキーボード';

  @override
  String get exploreFilters => 'フィルター';

  @override
  String exploreFiltersActive(int count) {
    return 'フィルター、$count 件適用中';
  }

  @override
  String get exploreGenre => 'ジャンル';

  @override
  String get exploreYear => '年';

  @override
  String get exploreRating => '評価';

  @override
  String get exploreTitleLanguage => 'タイトル言語';

  @override
  String get exploreAnyGenre => 'すべてのジャンル';

  @override
  String get exploreAnyYear => 'すべての年';

  @override
  String get exploreAnyRating => 'すべての評価';

  @override
  String exploreRatingAtLeast(int rating) {
    return '★ $rating 以上';
  }

  @override
  String exploreLanguageChip(String language) {
    return '言語：$language';
  }

  @override
  String exploreTitleLanguageChip(String language) {
    return 'タイトル：$language';
  }

  @override
  String get exploreClear => 'クリア';

  @override
  String get exploreDone => '完了';

  @override
  String get exploreRemoveFilter => 'フィルターを解除';

  @override
  String get exploreTitleRomaji => 'ローマ字';

  @override
  String get exploreTitleNative => '原語';

  @override
  String get exploreTrendingTvShows => '話題のドラマ';

  @override
  String get exploreAiringToday => '今日放送';

  @override
  String get exploreAnimeTrending => '今話題の作品';

  @override
  String get exploreAnimeAiredRecently => '最近放送開始';

  @override
  String get exploreAnimeTopSeason => '今期の高評価アニメ';

  @override
  String get exploreAnimeBestLastSeason => '前期の高評価アニメ';

  @override
  String get exploreNeedsTmdbKey => '「探索」には TMDB キーが必要です';

  @override
  String get exploreNeedsTmdbKeyHint =>
      '映画とドラマは TMDB から取得します。アニメと Stremio にキーは必要ありません。';

  @override
  String get exploreRowFailed => 'この一覧を読み込めませんでした';

  @override
  String get exploreLoadFailed => '「探索」を読み込めませんでした';

  @override
  String exploreRated(String score) {
    return '★ $score';
  }

  @override
  String get titleTmdbUnreachable => 'TMDB に接続できないため、ソースを検索できません';

  @override
  String get sourcesCached => 'キャッシュ済み';

  @override
  String get sourcesOpensApp => '別アプリ';

  @override
  String get libraryHistory => '履歴';

  @override
  String get libraryNoDownloadsHint =>
      'ダウンロードした映画やエピソードをここで再生できます。オフラインでも視聴できます。';

  @override
  String get libraryNoBookmarks => 'ブックマークはありません';

  @override
  String get libraryNoBookmarksHint => '作品の詳細ページでブックマークすると、ここに表示されます。';

  @override
  String get libraryNoHistory => 'まだ何もありません';

  @override
  String get libraryNoHistoryHint => '視聴した作品がここに表示されます。';

  @override
  String get libraryDownloadsFailed => 'ダウンロードを読み込めませんでした';

  @override
  String get libraryBookmarksFailed => 'ブックマークを読み込めませんでした';

  @override
  String get libraryHistoryFailed => '履歴を読み込めませんでした';

  @override
  String get bookmark => 'ブックマーク';

  @override
  String get settingsFullScreenLine =>
      'アプリを全画面で表示し、プレイヤーをテレビ用レイアウトにします。テレビにつないだパソコン向けです。';

  @override
  String get settingsGeneralLine => '言語、起動時のタブ、視聴履歴';

  @override
  String get settingsSystemDefault => 'システムのデフォルト';

  @override
  String get settingsWatchHistoryOn => '「続きから見る」に使用されます';

  @override
  String get searchChipSiteCheck => '認証待ち';

  @override
  String searchChipLabelSiteCheck(String provider) {
    return '$provider、ロボット認証待ち';
  }

  @override
  String get searchCheckStateChecking => '自動認証中…';

  @override
  String get searchCheckStateOpening => '認証画面を開いています…';

  @override
  String get sourcesOpen => '開く';

  @override
  String get sourcesPeerToPeer => 'P2P';

  @override
  String extensionFailedBlocked(String host) {
    return '$host に接続をブロックされました。VPN を使わずにお試しください';
  }

  @override
  String extensionFailedHttp(String host, String status) {
    return '$host がエラー $status を返しました';
  }

  @override
  String get extensionNotHandled => 'この種類の作品には対応していません';

  @override
  String sourcesOfSystem(String system) {
    return '$system のソース';
  }

  @override
  String get sourcesAsking => 'アドオンで検索中…';

  @override
  String get sourcesSearchingLinks => 'ソースを検索中…';

  @override
  String sourcesFromAddons(int links, int addons) {
    String _temp0 = intl.Intl.pluralLogic(
      addons,
      locale: localeName,
      other: 'アドオン $addons 個',
    );
    String _temp1 = intl.Intl.pluralLogic(
      links,
      locale: localeName,
      other: 'ソース $links 件',
    );
    return '$_temp0から$_temp1';
  }

  @override
  String sourcesFound(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'ソースが $count 件見つかりました',
    );
    return '$_temp0';
  }

  @override
  String sourcesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'ソース $count 件',
    );
    return '$_temp0';
  }

  @override
  String sourcesCountUnavailable(int count, int unavailable) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'ソース $count 件',
    );
    return '$_temp0、$unavailable 件利用不可';
  }

  @override
  String sourcesWorking(int count) {
    return '$count 件利用可能';
  }

  @override
  String sourcesWorkingUnavailable(int working, int unavailable) {
    return '$working 件利用可能、$unavailable 件利用不可';
  }

  @override
  String sourcesUnavailable(int count) {
    return '$count 件利用不可';
  }

  @override
  String get sourcesTopPick => 'おすすめ';

  @override
  String sourcesReady(int count) {
    return '再生可能（$count）';
  }

  @override
  String get sourcesTested => 'テスト済み';

  @override
  String get sourcesDirect => '直リンク';

  @override
  String get sourcesNoneForTitle => 'この作品のソースはありません';

  @override
  String get sourcesWaiting => '待機中…';

  @override
  String sourcesBlocked(int status) {
    return 'アクセス拒否（$status）';
  }

  @override
  String sourcesNotFound(int status) {
    return '見つかりません（$status）';
  }

  @override
  String get sourcesUnreachable => '接続不可';

  @override
  String get sourcesTimedOut => 'タイムアウト';

  @override
  String get sourcesClearFilters => 'フィルターをクリア';

  @override
  String get sourcesEmptyNoneOn =>
      'ソースを検索できるアドオンやスクレイパーが有効になっていません。「拡張機能」で追加してください。';

  @override
  String get sourcesEmptyNoId => 'この作品には TMDB ID も IMDb ID もないため、ソースを検索できません';

  @override
  String get sourcesEmptyNotHandledAddons => 'この種類の作品のソースを提供するアドオンがありません。';

  @override
  String get sourcesEmptyNotHandledScrapers => 'この種類の作品のソースを提供するスクレイパーがありません。';

  @override
  String get sourcesEmptyNotHandledBoth => 'この種類の作品のソースを提供するアドオンやスクレイパーがありません。';

  @override
  String get sourcesEmptyNothingFoundAddons => 'この作品のソースは、どのアドオンにもありませんでした。';

  @override
  String get sourcesEmptyNothingFoundBoth =>
      'この作品のソースは、どのアドオンにもスクレイパーにもありませんでした。';

  @override
  String get sourcesEmptyAllFailedAddons =>
      'すべてのアドオンが失敗しました。接続を確認するか、アドオンを更新してください。';

  @override
  String get sourcesEmptyAllFailedBoth =>
      'すべてのアドオンとスクレイパーが失敗しました。接続を確認するか、拡張機能を更新してください。';

  @override
  String sourcesEmptySomeFailedAddons(int failed, int total) {
    return 'ソースが見つかりませんでした。アドオン $total 個のうち $failed 個が失敗しました。';
  }

  @override
  String sourcesEmptySomeFailedBoth(int failed, int total) {
    return 'ソースが見つかりませんでした。アドオンとスクレイパー $total 個のうち $failed 個が失敗しました。';
  }

  @override
  String get bookmarkRemoved => 'ブックマークから削除しました';

  @override
  String get libraryUndo => '元に戻す';

  @override
  String get libraryCantOpen => 'この作品はここから開けません。';

  @override
  String get libraryRemoveFailed => '削除できませんでした。もう一度お試しください。';

  @override
  String get libraryStillLoading => '拡張機能を読み込んでいます。しばらくしてからもう一度お試しください。';

  @override
  String get historyTitle => '視聴履歴';

  @override
  String get historyOff => '視聴履歴の記録がオフのため、新しい項目は追加されません。';

  @override
  String get libraryDownloadQueue => 'ダウンロード一覧';

  @override
  String get libraryInProgress => '進行中';

  @override
  String libraryCountDownloading(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString 件ダウンロード中';
  }

  @override
  String libraryCountQueued(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString 件順番待ち';
  }

  @override
  String libraryCountWaiting(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString 件待機中';
  }

  @override
  String libraryCountPaused(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString 件一時停止中';
  }

  @override
  String libraryCountFailed(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString 件失敗';
  }

  @override
  String libraryCountDone(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString 件完了';
  }

  @override
  String get libraryStatusQueued => '順番待ち';

  @override
  String get libraryStatusStarting => '開始中';

  @override
  String get libraryStatusWaiting => '待機中';

  @override
  String get libraryReasonNoSpace => '空き容量不足';

  @override
  String get libraryReasonConnection => '接続が切れました';

  @override
  String get libraryReasonNoAccess => 'フォルダにアクセスできません';

  @override
  String get libraryReasonLink => 'リンクが無効になりました';

  @override
  String get libraryReasonNoLink => 'ソースが見つかりませんでした';

  @override
  String get libraryFindsLink => '新しいリンクを検索中';

  @override
  String get libraryReasonUnsupported => 'この種類は保存できません';

  @override
  String get libraryFileGone => 'ファイルが見つかりません。移動または削除されています。';

  @override
  String get libraryFileOutOfReach => 'フォルダにアクセスできません。カードやドライブは接続されていますか？';

  @override
  String libraryEpisodeNamed(String number, String name) {
    return '$number：$name';
  }

  @override
  String get libraryShowEpisodes => 'エピソードを表示';

  @override
  String get libraryHideEpisodes => 'エピソードを隠す';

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
  String get settingsGroupPreferences => '基本設定';

  @override
  String get settingsGroupApp => 'アプリ';

  @override
  String get settingsSkystreamLine => 'リポジトリとその拡張機能';

  @override
  String get settingsNuvioLine => 'ソースを検索するスクレイパー';

  @override
  String get settingsStremioLine => 'カタログ、ソース、字幕';

  @override
  String get settingsAppLine => '開発者向けオプション';

  @override
  String get settingsAboutLine => '開発者、コミュニティ、バージョン';

  @override
  String get settingsNotSaved => '保存できませんでした。この変更はアプリを閉じるまで有効です。';

  @override
  String get settingsSkystream => 'SkyStream プロバイダー';

  @override
  String get settingsApp => 'アプリデータと開発者';

  @override
  String sourceNumber(int number) {
    return 'ソース $number';
  }

  @override
  String get librarySelect => '選択';

  @override
  String librarySelectedCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString 件選択中';
  }

  @override
  String librarySelectedOf(int selected, int count) {
    final intl.NumberFormat selectedNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String selectedString = selectedNumberFormat.format(selected);
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString 件中 $selectedString 件選択中';
  }

  @override
  String get librarySelectAll => 'すべて選択';

  @override
  String get libraryDeselectAll => 'すべて解除';

  @override
  String get libraryCancelSelection => '選択をキャンセル';

  @override
  String get librarySelectDone => '完了';

  @override
  String get libraryDeleteSelected => '選択した項目を削除';

  @override
  String libraryDeleteCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString 件を削除';
  }

  @override
  String get libraryDeleteOne => 'このダウンロードを削除しますか？';

  @override
  String libraryDeleteEpisodes(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString 話を削除しますか？',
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
      other: '$countString 件のダウンロードを削除しますか？',
    );
    return '$_temp0';
  }

  @override
  String libraryDeleteOneBody(String name) {
    return '「$name」がこのデバイスから削除されます。';
  }

  @override
  String libraryDeleteManyBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'このデバイスから削除されます。',
    );
    return '$_temp0';
  }

  @override
  String libraryDeleteFrees(String size) {
    return '$size の空き容量が増えます。';
  }

  @override
  String libraryDeletePartBody(String name) {
    return '「$name」のダウンロード済みの部分が削除されます。';
  }

  @override
  String libraryDeletePartsBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'ダウンロード済みの部分が削除されます。',
    );
    return '$_temp0';
  }

  @override
  String get libraryRemoveQuestion => '一覧から削除しますか？';

  @override
  String libraryRemoveGone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'ファイルはすでになくなっています。',
    );
    return '$_temp0';
  }

  @override
  String libraryRemoveOutOfReach(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '現在アクセスできないため、ファイルはそのまま残ります。',
    );
    return '$_temp0';
  }

  @override
  String libraryRefusedOne(String name) {
    return '「$name」を削除できませんでした';
  }

  @override
  String libraryRefusedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 件のダウンロードを削除できませんでした',
    );
    return '$_temp0';
  }

  @override
  String libraryRefusedBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'ファイルはそのまま残ります。一覧からのみ削除しますか？',
    );
    return '$_temp0';
  }

  @override
  String get libraryKeep => '残す';

  @override
  String libraryStayOutOfReach(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 件のダウンロードは一覧に残ります。現在フォルダにアクセスできません。',
    );
    return '$_temp0';
  }

  @override
  String libraryStayRefused(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 件のダウンロードを削除できなかったため、一覧に残ります。',
    );
    return '$_temp0';
  }

  @override
  String get libraryRemoveLater => 'まだ削除できません。しばらくしてからもう一度お試しください。';

  @override
  String get libraryDeleted => '削除しました';

  @override
  String get libraryCancelDownload => 'ダウンロードを中止';

  @override
  String get libraryCancelQuestion => 'このダウンロードを中止しますか？';

  @override
  String libraryCancelBody(String size) {
    return 'ダウンロード済みの $size が削除されます。';
  }

  @override
  String get libraryDownloadFailed => 'ダウンロードに失敗しました';

  @override
  String libraryStartFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 件のダウンロードを開始できませんでした。もう一度お試しください。',
      one: 'ダウンロードを開始できませんでした。もう一度お試しください。',
    );
    return '$_temp0';
  }

  @override
  String get libraryQueuedHint => 'ほかのダウンロードが終わると開始します。';

  @override
  String get libraryWaits => '自動的に再開します。';

  @override
  String get libraryWaitsNetwork => '接続がありません。自動的に再開します。';

  @override
  String get libraryWaitsBusy => 'サイトが混み合っています。自動的に再開します。';

  @override
  String get libraryOnlyWhileOpen => 'SkyStream を開いている間だけダウンロードします。';

  @override
  String get libraryReasonTooLarge => 'このドライブには 4 GB を超えるファイルを保存できません';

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
    return '$hours 時間 $minutes 分';
  }

  @override
  String libraryTimeMinutes(String minutes) {
    return '$minutes 分';
  }

  @override
  String get libraryTimeSoon => '1 分未満';

  @override
  String get libraryPauseAll => 'すべて一時停止';

  @override
  String get libraryResumeAll => 'すべて再開';

  @override
  String get libraryDownloadAgain => '再ダウンロード';

  @override
  String get libraryWaitingNetwork => '接続なし';

  @override
  String get libraryWaitingBusy => 'サイト混雑中';

  @override
  String libraryTimeLeft(String time) {
    return '残り $time';
  }

  @override
  String get playerReasonUnsupported => 'この種類のソースはこのデバイスでは再生できません';

  @override
  String get homePreviousSlide => '前のスライド';

  @override
  String get homeNextSlide => '次のスライド';

  @override
  String get bookmarkAdded => 'ブックマークに追加しました';

  @override
  String syncedRemoved(String title) {
    return '「$title」を Trakt から削除しました';
  }

  @override
  String get exploreSource => '「探索」の表示内容';

  @override
  String get exploreSourceMovies => '映画・ドラマ';

  @override
  String get exploreSourceMoviesFrom => 'TMDB の映画とドラマ';

  @override
  String get exploreSourceAnimeFrom => 'AniList のアニメ';

  @override
  String exploreSourceNamed(String source) {
    return '「探索」の表示内容：$source';
  }

  @override
  String get exploreFilterOn => 'フィルター適用中';

  @override
  String get searchProvidersNone => '一致するプロバイダーはありません';

  @override
  String get homeRefresh => '再読み込み';

  @override
  String get exploreHeroFailed => '作品を読み込めませんでした';

  @override
  String get exploreNothingMatches => 'フィルターに合う作品はありません';

  @override
  String get exploreNothingHere => '現在表示できる作品はありません';

  @override
  String get settingsGroupAccounts => 'アカウントとネットワーク';

  @override
  String get settingsLinkElsewhere => 'スマートフォンまたはパソコンでこのアドレスを開いてください';

  @override
  String get settingsLinkNotOpened => 'このアドレスを開けませんでした';

  @override
  String libraryEpisodeVoice(String episode, String voice) {
    return '$episode（$voice）';
  }

  @override
  String titleEpisodeNumber(int number) {
    return '第 $number 話';
  }

  @override
  String get titleEpisodeNoName => 'エピソード';

  @override
  String titleEpisodesInRange(String range) {
    return '第 $range 話';
  }

  @override
  String titleSpokenRating(String score) {
    return '評価 $score';
  }

  @override
  String titleSpokenMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 分',
    );
    return '$_temp0';
  }

  @override
  String titleSpokenMinutesLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '残り $count 分',
    );
    return '$_temp0';
  }

  @override
  String titlePlayerNotInstalled(String player) {
    return '$player がインストールされていないため、内蔵プレイヤーで再生しました。';
  }

  @override
  String titlePlayerFailed(String player) {
    return '$player で開けなかったため、内蔵プレイヤーで再生しました。';
  }

  @override
  String titlePlayerMayFail(String player) {
    return '$player ではこのソースを再生できない可能性があります。';
  }

  @override
  String get sourcesRefresh => '再読み込み';

  @override
  String get sourcesDetails => '詳細';

  @override
  String get sourcesDetailsHide => '隠す';

  @override
  String sourcesStatusAddons(int count) {
    return 'アドオンの状態 · $count';
  }

  @override
  String sourcesStatusScrapers(int count) {
    return 'Nuvio スクレイパー · $count';
  }

  @override
  String sourcesStatusBoth(int count) {
    return 'アドオンとスクレイパー · $count';
  }

  @override
  String sourcesTriedIds(String ids) {
    return '検索に使った ID：$ids';
  }

  @override
  String get sourcesCopy => 'コピー';

  @override
  String get sourcesCopied => '診断情報をコピーしました';

  @override
  String get sourcesWhy => '理由を見る';

  @override
  String get sourcesNoLink => 'このソースには使用できるリンクがありません。';

  @override
  String sourcesOpenFailed(String name) {
    return '$name を開けませんでした。';
  }

  @override
  String get seasonSpecials => '特別編';

  @override
  String get libraryNoticeRunning => 'ダウンロード中';

  @override
  String get libraryNoticeFinished => 'ダウンロード完了';

  @override
  String get libraryNoticeStopped => '停止しました。続けるには SkyStream を開いてください。';

  @override
  String playerNameAndState(String name, String state) {
    return '$name：$state';
  }

  @override
  String get watchParty => 'ウォッチパーティー';

  @override
  String get partyStart => 'ウォッチパーティーを開始';

  @override
  String get partyAbout => 'それぞれが自分の拡張機能で再生します。再生位置、一時停止、チャットを全員で共有できます。';

  @override
  String get partyCode => '参加用コード';

  @override
  String get partyShare => '共有';

  @override
  String partyInvitation(String title, String code) {
    return 'SkyStream で「$title」を一緒に見よう。「設定」を開いて「コードで参加」を選び、$code を入力してね。';
  }

  @override
  String get partyHere => '参加中のメンバー';

  @override
  String get partyInvite => '招待';

  @override
  String get partyChat => 'チャット';

  @override
  String partyYou(String name) {
    return '$name（自分）';
  }

  @override
  String get partyGuest => 'ゲスト';

  @override
  String get partyHost => 'ホスト';

  @override
  String get partyReady => '準備完了';

  @override
  String get partyLooking => 'ソースを検索中';

  @override
  String get partyNoSource => 'ソースが見つかりません';

  @override
  String get partyAway => '離席中';

  @override
  String get partyTogether => '全員で再生開始';

  @override
  String get partyHostStarts => 'ホストが再生を開始します。';

  @override
  String get partyComeBack => '再生画面に戻る';

  @override
  String get partyMissing =>
      '拡張機能にこの作品が見つかりませんでした。自分でソースを選ぶと、ほかのメンバーと同じ位置で再生されます。';

  @override
  String get partyByHand => 'ソースを選ぶと、ほかのメンバーと同じ位置で再生されます。';

  @override
  String get partyEveryone => '全員に一時停止を許可';

  @override
  String get partyLeave => 'パーティーから退出';

  @override
  String get partyName => '自分の名前';

  @override
  String get partyJoin => 'コードで参加';

  @override
  String get partyJoinLine => 'ほかの人が開始したウォッチパーティーに参加して、一緒に視聴します';

  @override
  String get partyJoinNow => '参加';

  @override
  String get partyCodeWrong => 'コードは英字と数字の 8 文字です。';

  @override
  String get partyConnecting => '接続中…';

  @override
  String get partyAgain => '再接続中…';

  @override
  String get partyNotThere => 'このコードのウォッチパーティーはありません。すでに終了した可能性があります。';

  @override
  String get partyFull => 'このウォッチパーティーは満員です。';

  @override
  String get partyTooMany => '試行回数が多すぎます。1 時間後にもう一度お試しください。';

  @override
  String get partyClosed => '現在、ウォッチパーティーを利用できません。しばらくしてからもう一度お試しください。';

  @override
  String get partyOffline => 'ウォッチパーティーに接続できません。接続を確認してください。';

  @override
  String get partyOver => 'ウォッチパーティーは終了しました。';

  @override
  String get partyMessage => 'メッセージ';

  @override
  String get partySend => '送信';

  @override
  String get partyNoMessages => 'メッセージはまだありません';

  @override
  String partyPaused(String name) {
    return '$name さんが全員の再生を一時停止しました';
  }

  @override
  String get partyYouPaused => '全員の再生を一時停止しました';

  @override
  String partyWaitingFor(String name) {
    return '$name さんを待っています';
  }

  @override
  String partyWaitingForMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 人を待っています',
    );
    return '$_temp0';
  }

  @override
  String partyPeople(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 人が参加中',
    );
    return '$_temp0';
  }

  @override
  String get partyOnlyHostPauses => '一時停止できるのはホストだけです';

  @override
  String get partyOnlyHostJumps => '再生位置を変更できるのはホストだけです';

  @override
  String get partyOnlyHostPicks => '再生する作品を選べるのはホストだけです';

  @override
  String get partyGoesOn => 'ウォッチパーティーに参加したままです。';

  @override
  String partySwitch(String title) {
    return '$title に切り替え';
  }

  @override
  String get partyNoSwitch => '現在、ほかの作品は選べません。';

  @override
  String playerOptionsSubtitles(String track) {
    return 'オプション、字幕：$track';
  }

  @override
  String get playerSeekBar => 'シークバー';

  @override
  String playerSpokenHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 時間',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 分',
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
    return '$length中 $time';
  }

  @override
  String get playerShowControls => '操作ボタンを表示';

  @override
  String get playerNextEpisode => '次のエピソード';

  @override
  String playerNextEpisodeIn(int count) {
    return '次のエピソードまで $count 秒';
  }

  @override
  String playerNextStartsAfter(int count) {
    return '$count 秒後に自動的に始まります';
  }

  @override
  String playerNextSkips(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'アニオリ回を $count 話スキップします',
    );
    return '$_temp0';
  }

  @override
  String get settingsNotSavedUndone => '保存できませんでした。';

  @override
  String get settingsPlayerLine => 'ジェスチャー、再生、画質、ボタン';

  @override
  String get settingsPlayerGestures => 'タッチジェスチャー';

  @override
  String get settingsPlayerPlayback => '再生';

  @override
  String get settingsPlayerControls => '操作ボタン';

  @override
  String get settingsMaximumVolume => '最大音量';

  @override
  String settingsVolumeLouder(int percent) {
    return '$percent% · 元の音量より大きい';
  }

  @override
  String settingsVolumeNoBoost(int percent) {
    return '$percent% · 増幅なし';
  }

  @override
  String get settingsMaximumVolumeHelp =>
      '100% を超えると、元の音量より大きな音で再生します。音の小さい映画は聞こえやすくなりますが、音の大きい映画では音割れすることがあります。';

  @override
  String get settingsQualityFilter => '画質フィルターモード';

  @override
  String get settingsQualityFilterAll => 'すべて表示（並べ替えのみ）';

  @override
  String get settingsQualityFilterAllLine => 'ソースは画質設定に合わせて並べ替えられ、非表示にはなりません。';

  @override
  String get settingsQualityFilterHideBelow => '設定より低い画質を非表示';

  @override
  String get settingsQualityFilterHideBelowLine =>
      '設定した画質以上のソースだけを表示します。該当するソースがない場合は、すべて表示します。';

  @override
  String get settingsQualityFilterHideAbove => '設定より高い画質を非表示';

  @override
  String get settingsQualityFilterHideAboveLine =>
      '設定した画質以下のソースだけを表示します（データセーバー）。該当するソースがない場合は、すべて表示します。';

  @override
  String get settingsQualityFilterNote => '画質設定（Wi-Fi/モバイル）が、このフィルターの基準になります。';

  @override
  String get settingsSubtitlesLine => 'デフォルト、サイズ、色、位置';

  @override
  String get settingsSubtitlesAppearance => '外観';

  @override
  String get settingsSubtitlesPreview => '字幕のプレビュー';

  @override
  String get settingsNetworkLine => 'DNS over HTTPS、GitHub プロキシ';

  @override
  String get settingsDnsLine => 'アプリ全体と拡張機能で、サイトのアドレスを暗号化された接続で調べます。';

  @override
  String settingsDnsSilent(String service) {
    return '$service · 応答がないため、デバイスの DNS を使用中';
  }

  @override
  String get settingsDnsAddressNeeded => 'https:// で始まるアドレスを入力してください';

  @override
  String settingsDnsNoAnswer(String host) {
    return '$host から応答がありません。';
  }

  @override
  String settingsDnsNotDns(String host) {
    return '$host は応答しましたが、DNS over HTTPS サーバーではありません。';
  }

  @override
  String settingsDnsRefused(String host) {
    return '$host がこのアプリへの応答を拒否しています。';
  }

  @override
  String settingsDnsBlocksAds(String host) {
    return '$host · 広告をブロック';
  }

  @override
  String get settingsSaveAnyway => 'このまま保存';

  @override
  String get libraryFolder => 'ダウンロード先';

  @override
  String get libraryFolderUsual => 'このデバイスの「ダウンロード」フォルダ';

  @override
  String get libraryFolderOther => '別のフォルダ';

  @override
  String get libraryFolderOtherHint => 'カード、ドライブなど';

  @override
  String get libraryFolderNote =>
      '動画は、選んだ場所の「Skystream」フォルダに保存されます。ダウンロード済みの動画は今の場所に残ります。';

  @override
  String get libraryFolderTrying => 'このフォルダに保存できるか確認中…';

  @override
  String get libraryFolderFull => 'このフォルダには空き容量がありません。';

  @override
  String get libraryFolderNotAllowed =>
      'アプリにこのフォルダへの保存が許可されていません。デバイスの設定で変更できます。';

  @override
  String get libraryFolderUnwritable => 'アプリはこのフォルダに保存できません。別のフォルダを選択してください。';

  @override
  String get libraryFolderGone => 'このフォルダにアクセスできません。ドライブやカードは接続されていますか？';

  @override
  String get libraryFolderNoWindow => 'このデバイスにはフォルダを選択する機能がありません。';

  @override
  String get libraryParallel => '同時ダウンロード数';

  @override
  String libraryParallelCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 件',
    );
    return '$_temp0';
  }

  @override
  String get libraryConnections => 'ダウンロードごとの接続数';

  @override
  String libraryConnectionsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 接続',
    );
    return '$_temp0';
  }

  @override
  String get libraryConnectionsNote =>
      '接続数を増やすと速くなることがあります。1 つの接続しか許可しないサイトもあります。';

  @override
  String get searchMoviesAndShows => '映画・ドラマ';

  @override
  String searchIn(String what) {
    return '検索対象：$what';
  }

  @override
  String searchStatusProviders(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'プロバイダー $count 個',
    );
    return '$_temp0';
  }

  @override
  String searchStatusAnswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 個応答済み',
    );
    return '$_temp0';
  }

  @override
  String searchStatusAllAnswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'すべて応答済み',
      one: '応答済み',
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
      other: '$count 個認証待ち',
    );
    return '$_temp0';
  }

  @override
  String get searchOneSearching => '検索中…';

  @override
  String get searchOneSiteCheck => 'ロボット認証を待っています';

  @override
  String searchOneSoFar(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'これまでに $count 件の結果',
    );
    return '$_temp0';
  }

  @override
  String get gridAddonGone => 'このアドオンは無効になっているか、インストールされていません';

  @override
  String get gridManageAddons => 'アドオンの管理';

  @override
  String get exploreSourceStremioFrom => 'アドオンのカタログ';

  @override
  String get exploreStremio => 'Stremio で探す';

  @override
  String exploreAddonCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'アドオン $count 個',
    );
    return '$_temp0';
  }

  @override
  String exploreCatalogCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'カタログ $count 件',
    );
    return '$_temp0';
  }

  @override
  String get exploreNoStreams =>
      'ソースを提供するアドオンがまだありません。再生するには、ソースを提供するアドオンをインストールしてください。';

  @override
  String get exploreNoAddons => 'アドオンはまだありません';

  @override
  String get exploreNoAddonsHint =>
      'カタログ用に Cinemeta をインストールし、次にソースを提供するアドオンをインストールしてください。';

  @override
  String get exploreNoCatalogs => '閲覧できるカタログがありません';

  @override
  String get exploreNoCatalogsHint => 'カタログを提供するアドオンがありません。Cinemeta なら提供できます。';

  @override
  String get exploreCatalogsEmpty => '現在、カタログは空です';

  @override
  String get exploreSearchNone => '結果が見つかりませんでした';

  @override
  String get exploreSearchNoneHint => '別のタイトルで検索するか、入力内容を確認してください。';

  @override
  String homeCheckRunning(String site) {
    return '$site で自動認証中…';
  }

  @override
  String get playerPlaysFromStartOnly => 'このソースは再生位置を変更できません。最初からのみ再生できます。';

  @override
  String get playerMinuteMissing => 'この動画には、約 1 分間の欠けている部分があります。';

  @override
  String get playerSubtitlesNotLoaded => 'この字幕を読み込めませんでした。';

  @override
  String get playerAudioNotPlayable => 'この音声トラックは再生できません。';

  @override
  String get playerReasonUndecodable => 'このデバイスではこの動画形式を再生できません';

  @override
  String get settingsDefaultPlayerNote =>
      '別のプレイヤーを使うには、あらかじめインストールが必要です。別のプレイヤーで視聴した作品は履歴に追加されません。';

  @override
  String get settingsLinkQrCode => 'このアドレスの QR コード';

  @override
  String get accountSubtitleServices => '字幕サービス';

  @override
  String get accountBuiltIn => 'アカウントなしで利用可能';

  @override
  String get accountOwnKey => '自分の API キーを使用中';

  @override
  String get accountKeySaved => 'API キー保存済み';

  @override
  String get accountNotSet => '未設定';

  @override
  String accountSignedInAs(String name) {
    return '$name としてログイン中';
  }

  @override
  String accountSetUp(String service) {
    return '$service を設定しました。';
  }

  @override
  String get accountKeyOptional => 'API キー（任意）';

  @override
  String get accountKeyNeeded => 'API キーを入力してください。';

  @override
  String get accountBothOrNeither => 'ユーザー名とパスワードは、両方入力するか、両方空欄にしてください。';

  @override
  String get accountShowPassword => 'パスワードを表示';

  @override
  String get accountCreate => 'アカウントを作成';

  @override
  String get accountGetKey => 'キーを取得';

  @override
  String get accountSubDlFetch => 'または、ログインしてキーを取得できます。パスワードは保存されません。';

  @override
  String accountKeyUnknown(String service) {
    return 'このキーは $service に登録されていません。アカウントからもう一度コピーしてください。';
  }

  @override
  String accountSignInRefused(String service) {
    return '$service のユーザー名またはパスワードが正しくありません。';
  }

  @override
  String accountWithoutKey(String service) {
    return 'この $service アカウントにはまだキーがありません。ウェブサイトで作成してください。';
  }

  @override
  String accountNoAnswer(String service) {
    return '$service に接続できません。接続を確認してください。';
  }

  @override
  String accountPause(String service) {
    return '$service へのアクセスが多すぎます。後でもう一度お試しください。';
  }

  @override
  String accountPauseMinutes(String service, int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: '$service へのアクセスが多すぎます。$minutes 分後にもう一度お試しください。',
    );
    return '$_temp0';
  }

  @override
  String accountBlocked(String service) {
    return '$service からデータではなくウェブページが返されました。ネットワークまたはロボット認証にブロックされている可能性があります。別のネットワークでお試しください。';
  }

  @override
  String accountBlockedTryDns(String service) {
    return '$service からデータではなくウェブページが返されました。ネットワークまたはロボット認証にブロックされている可能性があります。別のネットワークを試すか、「設定 › ネットワーク」で「DNS over HTTPS（DoH）」をオンにしてください。';
  }

  @override
  String accountUnreadable(String service) {
    return '$service からの応答を SkyStream で解釈できませんでした。';
  }

  @override
  String get accountUnprotected =>
      'このパソコンの安全な保存領域に、SkyStream のログイン情報を保存できません。代わりにアプリの設定ファイルに保存されるため、ほかのプログラムから読み取られる可能性があります。';

  @override
  String get settingsIntegrations => '連携サービスとメタデータ';

  @override
  String get settingsIntegrationsLine => 'TMDB キー、スキップボタン';

  @override
  String get settingsMetadata => 'メタデータ';

  @override
  String get settingsSkipping => 'スキップボタン';

  @override
  String get settingsAnimeSkip => 'AnimeSkip';

  @override
  String get settingsAnimeSkipLine => 'アニメのオープニングとエンディングを検出 · ベータ版';

  @override
  String get settingsIntroDb => 'IntroDB';

  @override
  String get settingsIntroDbLine => 'シリーズのオープニングを検出 · ベータ版';

  @override
  String get accountTmdbKey => 'TMDB API キー';

  @override
  String get accountTmdbNuvio => 'Nuvio のキーを使用中';

  @override
  String get accountTmdbMissing => '未設定です。「探索」とポスターの表示に必要です。';

  @override
  String get accountTmdbHelp =>
      '「探索」の映画とドラマ、ポスター、説明は TMDB から取得します。自分のキーは無料で作成できます。';

  @override
  String get accountTmdbLongToken =>
      'これは TMDB の長いアクセストークンです。短いほうの API キーをコピーしてください。';

  @override
  String get accountTmdbEnter => 'TMDB キーを入力';

  @override
  String get accountNuvioTmdbKey => 'Nuvio の TMDB キーを削除';

  @override
  String get accountNuvioTmdbKeyLine => '以前 Nuvio プラグイン用に保存したキー';

  @override
  String get accountNuvioTmdbRemove => 'Nuvio の TMDB キーを削除しますか？';

  @override
  String get accountNuvioTmdbRemoveBody =>
      '以後、Nuvio プラグインはアプリのほかの機能と同じキーを使用します。';

  @override
  String accountSignInEnded(String service) {
    return '$service のログインが無効になりました。';
  }

  @override
  String get accountSignInAgain => '「設定 › アカウント」で再度ログインしてください。';

  @override
  String get accountTrakt => 'Trakt';

  @override
  String get accountSimkl => 'Simkl';

  @override
  String get accountMyAnimeList => 'MyAnimeList';

  @override
  String get accountAniList => 'AniList';

  @override
  String get accountTracking => '視聴記録';

  @override
  String get accountSectionLine => '字幕、視聴記録、Debrid など';

  @override
  String get accountConnected => '連携済み';

  @override
  String get accountNotConnected => '未連携';

  @override
  String get accountEnded => 'ログインが無効になりました。再度ログインしてください。';

  @override
  String get accountStuck => 'ログイン情報を読み取れません。もう一度試すか、再度ログインしてください。';

  @override
  String get accountStuckKeyring =>
      'ログイン情報を読み取れません。キーリングのロックを解除するか、再度ログインしてください。';

  @override
  String accountConnect(String service) {
    return '$service と連携';
  }

  @override
  String accountCodeHelpOpen(String service) {
    return '$service のページを開き、SkyStream を許可してください。コードは自動で入力されます。';
  }

  @override
  String get accountCodeHelpScan => 'または、スマートフォンで QR コードを読み取ってください。';

  @override
  String get accountCodeHelpTv =>
      'スマートフォンで QR コードを読み取るか、いずれかのデバイスでこのアドレスを開いてコードを入力してください。次に、開いたページで SkyStream を許可してください。';

  @override
  String accountCodeOpen(String site) {
    return '$site を開く';
  }

  @override
  String get accountCodeCopy => 'コードをコピー';

  @override
  String get accountCodeAsking => 'コードを取得中…';

  @override
  String accountCodeWaiting(String service) {
    return '$service での許可を待っています…';
  }

  @override
  String accountCodeTrying(String service) {
    return '$service に接続できません。再試行中…';
  }

  @override
  String accountCodeNoBrowser(String address) {
    return 'ブラウザが開きませんでした。いずれかのデバイスで $address を開き、コードを入力してください。';
  }

  @override
  String get accountCodeExpired => 'コードの有効期限が切れました。';

  @override
  String get accountCodeNew => '新しいコードを取得';

  @override
  String accountDeclined(String service) {
    return '$service で連携が許可されませんでした。';
  }

  @override
  String accountReadOnly(String service) {
    return '$service で許可されたのは読み取りのみのため、何も送信できませんでした。SkyStream に書き込みも許可してください。';
  }

  @override
  String accountWrongApp(String service) {
    return '$service がこのバージョンの SkyStream に対応していません。アップデートで解決する場合があります。';
  }

  @override
  String get accountNotKept => 'このデバイスにログイン情報を保存できなかったため、連携されていません。';

  @override
  String get accountNoOwnBrowser => 'SkyStream の内蔵ブラウザを起動できません。';

  @override
  String get accountNoOwnBrowserWindows =>
      'SkyStream の内蔵ブラウザを起動できません。Windows 10 では Microsoft の WebView2 Runtime が必要です。';

  @override
  String accountNotConnectedTitle(String service) {
    return '$service と連携できませんでした';
  }

  @override
  String accountIsConnected(String service) {
    return '$service と連携しました。';
  }

  @override
  String get accountDisconnect => '連携を解除';

  @override
  String accountDisconnectAsk(String service) {
    return '$service との連携を解除しますか？';
  }

  @override
  String accountDisconnectBody(String service) {
    return '視聴記録は $service に残ります。';
  }

  @override
  String accountDisconnectWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'まだ送信されていない視聴記録が $count 件あり、失われます。',
    );
    return '$_temp0';
  }

  @override
  String accountEndedTitle(String service) {
    return '$service のログインが無効になりました';
  }

  @override
  String accountStuckTitle(String service) {
    return '$service のログイン情報を読み取れません';
  }

  @override
  String accountRenewBody(String service) {
    return '視聴記録の同期を続けるには、再度ログインしてください。連携を解除しても、視聴記録は $service に残ります。';
  }

  @override
  String accountRenewWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'まだ送信されていない視聴記録が $count 件あります。連携を解除すると失われます。',
    );
    return '$_temp0';
  }

  @override
  String get accountRenew => '再度ログイン';

  @override
  String get playerTooHeavy => 'この動画はこのデバイスには負荷が高すぎます。';

  @override
  String playerTooHeavyLighter(String options, String tab) {
    return 'この動画はこのデバイスには負荷が高すぎます。より軽い選択肢：$options › $tab';
  }

  @override
  String get playerReasonNotSafe => '接続が安全ではありません。デバイスの日付と時刻を確認してください';

  @override
  String get playerReasonLinkGone => 'リンクが無効になりました';

  @override
  String get playerPanelSourceSoftware => 'ソフトウェアでデコード中';

  @override
  String get playerPanelSourceChecked => 'ロボット認証済み';

  @override
  String get playerPanelAudioUnread => '音声トラックを読み取れませんでした';

  @override
  String get playerPanelAudioDelayKept => 'この作品用に保存済み';

  @override
  String get playerPanelTrackForced => '強制';

  @override
  String get playerPanelTrackSdh => 'SDH';

  @override
  String get playerPanelTrackCommentary => 'コメンタリー';

  @override
  String get playerPanelSubtitleFailed => '読み込めませんでした · 再試行';

  @override
  String get playerPanelSubtitleUnread => '字幕を読み取れませんでした';

  @override
  String get playerPanelSubtitleNoEpisode => 'このエピソードはファイルにありません';

  @override
  String get playerPanelSubtitleNoPicker => 'このデバイスにはファイルを選択するアプリがありません';

  @override
  String get playerPanelSubtitleSecond => '第 2 字幕';

  @override
  String get playerSearchAllLanguages => 'すべての言語';

  @override
  String get playerStyleStyled => 'スタイル付き字幕';

  @override
  String get playerStyleAsMade => '元のスタイル';

  @override
  String get playerStyleMine => '自分のスタイル';

  @override
  String get playerStatsEngine => 'エンジン';

  @override
  String get playerStatsPicture => '映像';

  @override
  String get playerStatsVideo => 'ビデオ';

  @override
  String get playerStatsHardware => 'ハードウェア';

  @override
  String get playerStatsSoftware => 'ソフトウェア';

  @override
  String get playerStatsBuffer => 'バッファ';

  @override
  String get playerStatsDropped => 'コマ落ち';

  @override
  String get playerStatsRow => '再生の統計情報';

  @override
  String get playerStatsRowLine => 'デコーダー、ビットレート、バッファ、コマ落ちを映像の上に表示します';

  @override
  String get playerSeekPicturesRow => 'シークバーのプレビュー画像';

  @override
  String get playerSubtitleLanguageAuto => 'アプリの言語。動画にない場合は英語';

  @override
  String playerStartupTrying(String source) {
    return '$source を試行中';
  }

  @override
  String get playerStartupChecking => 'ソースを確認中…';

  @override
  String get playerStartupHeld => 'ソースを選択';

  @override
  String get playerStartupChooseFile => 'ファイルを選択';

  @override
  String playerStartupFiles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 個のファイル',
    );
    return '$_temp0';
  }

  @override
  String get playerStartupTryAgain => '再試行';

  @override
  String get playerStartupElsewhere => '別のプレイヤーで開く';

  @override
  String playerStartupElsewhereIn(String player) {
    return '$player で開く';
  }

  @override
  String playerStartupElsewhereLost(String player, String headers) {
    return '$player は $headers を送信できません。このソースには必要な可能性があります。';
  }

  @override
  String playerStartupElsewhereOver(String player) {
    return '$player では最初から再生されます。';
  }

  @override
  String playerStartupElsewhereMissing(String player) {
    return '$player はこのデバイスにありません。';
  }

  @override
  String playerStartupElsewhereFailed(String player) {
    return '$player でリンクを開けませんでした。';
  }

  @override
  String get nuvioSearchForStreams => 'ソースを検索';

  @override
  String get stremioSearchAddons => 'Stremio アドオンで検索';

  @override
  String sourcesDebridSending(String service) {
    return '$service にマグネットリンクを送信中…';
  }

  @override
  String get sourcesDebridReading => 'トレントの内容を読み取り中…';

  @override
  String sourcesDebridPreparing(String service) {
    return '$service：準備中…';
  }

  @override
  String sourcesDebridFetching(String service, int percent) {
    return '$service：ダウンロード中 $percent%';
  }

  @override
  String get sourcesDebridUnlocking => '直リンクを取得中…';

  @override
  String get titleForgetFailed => 'この作品を履歴から削除できませんでした';

  @override
  String get titleStillLoading => '読み込み中です。いつもより時間がかかっています。';

  @override
  String get titleOpening => '開いています…';

  @override
  String get titleBookmarked => 'ブックマーク済み';

  @override
  String get titleNameCopied => 'クリップボードにコピーしました';

  @override
  String titleRuntimeShort(int count) {
    return '$count 分';
  }

  @override
  String titleRuntimeHours(int hours) {
    return '$hours 時間';
  }

  @override
  String titleRuntimeLong(int hours, int minutes) {
    return '$hours 時間 $minutes 分';
  }

  @override
  String titleEpisodeOfSeason(int number, int season) {
    return 'シーズン $season 第 $number 話';
  }

  @override
  String get titleNextEpisode => '次のエピソード';

  @override
  String titleAirsIn(String episode) {
    return '$episodeの放送まで';
  }

  @override
  String get titleAiringNow => '放送中';

  @override
  String titleDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days 日',
    );
    return '$_temp0';
  }

  @override
  String titleHours(int hours) {
    return '$hours 時間';
  }

  @override
  String get titleSortAscending => 'エピソードの並べ替え：昇順';

  @override
  String get titleSortDescending => 'エピソードの並べ替え：降順';

  @override
  String titleSpokenRange(int from, int to) {
    return '第 $from 話から第 $to 話';
  }

  @override
  String titleChangeRange(String episodes) {
    return '$episodes、範囲を変更';
  }

  @override
  String titlePlaySpecial(String label, int episode) {
    return '$label 特別編 $episode';
  }

  @override
  String titleSpecialNumber(int episode) {
    return '特別編 $episode';
  }

  @override
  String get titleMarkWatched => '視聴済みにする';

  @override
  String get titleMarkUnwatched => '未視聴にする';

  @override
  String get titleMarkUpTo => 'このエピソードまで視聴済みにする';

  @override
  String titleMarkedWatched(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString 話を視聴済みにしました',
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
      other: '$countString 話を未視聴にしました',
    );
    return '$_temp0';
  }

  @override
  String titleUndoMarks(String what) {
    return '元に戻す：$what';
  }

  @override
  String titleUndoIsAbove(String what) {
    return '$what。エピソードの上のボタンで元に戻せます。';
  }

  @override
  String get titleMarksUndone => '元に戻しました';

  @override
  String get titleUndoFailed => '元に戻せませんでした。もう一度お試しください。';

  @override
  String titleMarkNoSeason(String season) {
    return '「$season」を読み込めませんでした。何も変更されていません。';
  }

  @override
  String get titleMarksNotSaved => '保存できませんでした。何も変更されていません。';

  @override
  String titleLoadingSeason(String season) {
    return '「$season」を読み込み中…';
  }

  @override
  String get titleSelectEpisodes => '複数選択';

  @override
  String get titleSelectThis => '選択';

  @override
  String titleSelectedCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString 話選択中';
  }

  @override
  String get titleSelectAll => 'すべて選択';

  @override
  String titleSelectWhole(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '全 $countString 話';
  }

  @override
  String get titleSelectSeasons => '全シーズン';

  @override
  String get titleStopSelecting => '選択を終了';

  @override
  String get titleUnwatched => '未視聴';

  @override
  String titleSelectNoSeason(String season) {
    return '「$season」を読み込めませんでした。選択は追加されていません。';
  }

  @override
  String get titleFiller => 'アニオリ';

  @override
  String get titleRecap => '総集編';

  @override
  String get titleSkipFiller => 'アニオリ回をスキップ';

  @override
  String get titleSkipFillerLine => 'アニオリ回と総集編';

  @override
  String get titleCast => 'キャスト';

  @override
  String titleCastVoice(String name) {
    return '声：$name';
  }

  @override
  String get titleTrailers => '予告編と関連動画';

  @override
  String get titleTrailer => '予告編';

  @override
  String titleTrailerNumber(int number) {
    return '予告編 $number';
  }

  @override
  String titleSourcesHaving(int having, int asked) {
    String _temp0 = intl.Intl.pluralLogic(
      asked,
      locale: localeName,
      other: 'プロバイダー $asked 個中 $having 個',
    );
    return '$_temp0';
  }

  @override
  String titleSourcesSearched(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 個のプロバイダーで検索しました',
    );
    return '$_temp0';
  }

  @override
  String titleSourcesUnanswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 個のプロバイダーから応答がありませんでした',
    );
    return '$_temp0';
  }

  @override
  String get titleSourcesSearching => 'プロバイダーで検索中';

  @override
  String get titleMoreLikeThis => '似ている作品';

  @override
  String get nuvioChooseEpisode => 'エピソードを選択';

  @override
  String nuvioScraperCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'スクレイパー $count 個',
    );
    return '$_temp0';
  }

  @override
  String stremioSearchAddonsForEpisode(int season, int episode) {
    return 'アドオンで検索：S$season E$episode';
  }

  @override
  String stremioAddonCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'アドオン $count 個',
    );
    return '$_temp0';
  }

  @override
  String sourcesCountNotSaved(int count, int others) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'ソース $count 件',
    );
    return '$_temp0、$others 件保存不可';
  }

  @override
  String get titleTorrentsStay => 'このデバイスでは、トレントは内蔵プレイヤーで再生されます。';

  @override
  String titleTorrentRefused(String player) {
    return 'SkyStream のバックグラウンド実行がシステムに許可されなかったため、$player ではなく内蔵プレイヤーで開きました。';
  }

  @override
  String titleTorrentUnclear(String player) {
    return 'このトレントには複数の動画があり、$player では選択できないため、内蔵プレイヤーで開きました。';
  }

  @override
  String get sourcesByHand => '手動で検索';

  @override
  String get sourcesByHandHelp =>
      'タイトルまたは TMDB ID を入力してください。Nuvio スクレイパーだけで再検索します。';

  @override
  String get sourcesByHandField => 'タイトルまたは TMDB ID';

  @override
  String get sourcesByHandNeedsKey =>
      'TMDB キーがない場合は、tmdb:603 のような ID のみ使用できます。';

  @override
  String get sourcesByHandImdbNeedsKey =>
      'IMDb ID には TMDB キーが必要です。TMDB ID はキーなしで使用できます。';

  @override
  String get sourcesByHandIsFilm => 'このアドレスは映画のものですが、この作品はシリーズです。';

  @override
  String get sourcesByHandIsSeries => 'このアドレスはシリーズのものですが、この作品は映画です。';

  @override
  String get sourcesByHandFailed => 'TMDB で検索できませんでした。ID での検索は利用できます。';

  @override
  String sourcesByHandId(String id) {
    return 'TMDB ID $id';
  }

  @override
  String get sourcesByHandReset => 'リセット';

  @override
  String sourcesSearchingFor(String title) {
    return '検索中：$title';
  }

  @override
  String get titleFindStreams => 'ソース一覧へ';

  @override
  String get titleDirectLinks => 'その他のソース';

  @override
  String get titleDirectFromScrapers => 'TMDB ID で見つかったソースを、おすすめ順に表示します。';

  @override
  String get titleDirectFromAddons => 'アドオンのソースを、おすすめ順に表示します。';

  @override
  String get titleDirectFromBoth => 'アドオンとスクレイパーのソースを、おすすめ順に表示します。';

  @override
  String get titleStreamsFromAddons => '有効なアドオンのソース';

  @override
  String get titleNoAddonHasIt => 'この作品のソースを提供するアドオンがありません。';

  @override
  String get titleNoDirectNotLinked =>
      'このアニメは TMDB に関連付けられていないため、ほかのソースは検索できません。';

  @override
  String get titleNoDirectNeedsKey => 'アプリに TMDB キーがないため、ほかのソースは検索できません。';

  @override
  String get titleNoDirectKeyRefused => 'TMDB にキーを拒否されたため、ほかのソースは検索できません。';

  @override
  String get titleNoDirectUnreachable => 'TMDB に接続できないため、ほかのソースは検索できません。';

  @override
  String get titleDetailRelease => '公開時期';

  @override
  String get titleDetailAwards => '受賞歴';

  @override
  String get titleDetailAddon => 'アドオン';

  @override
  String get titleDetailImdbId => 'IMDb ID';

  @override
  String get titleStatusRumored => '噂の段階';

  @override
  String get titleStatusPlanned => '企画中';

  @override
  String get titleStatusInProduction => '制作中';

  @override
  String get titleStatusPostProduction => '編集・仕上げ中';

  @override
  String get titleStatusReleased => '公開済み';

  @override
  String get titleStatusReturning => '継続中';

  @override
  String get titleStatusEnded => '終了';

  @override
  String get titleStatusPilot => 'パイロット版';

  @override
  String get titleStatusNotReleased => '未公開';

  @override
  String get titleStatusOnHiatus => '休止中';

  @override
  String titleCreditDirector(String names) {
    return '監督：$names';
  }

  @override
  String titleCreditCreator(String names) {
    return 'クリエイター：$names';
  }

  @override
  String titleCreditWriter(String names) {
    return '脚本：$names';
  }

  @override
  String titleNamesAndOthers(String names, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$names、ほか $count 人',
    );
    return '$_temp0';
  }

  @override
  String get downloadIsQueued => 'ダウンロード順番待ち';

  @override
  String get downloadIsStarting => 'ダウンロード開始中';

  @override
  String downloadIsRunning(String percent) {
    return 'ダウンロード中 $percent';
  }

  @override
  String get downloadIsPaused => 'ダウンロード一時停止中';

  @override
  String get downloadIsWaiting => 'ダウンロード待機中';

  @override
  String downloadPercentSpoken(int percent) {
    final intl.NumberFormat percentNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String percentString = percentNumberFormat.format(percent);

    return '$percentString パーセント';
  }

  @override
  String get titleDetailWriter => '脚本';

  @override
  String get titleProduction => '製作会社';

  @override
  String titleTagline(String tagline) {
    return '「$tagline」';
  }

  @override
  String get titleSelectSource => 'ソースを選択';

  @override
  String get titleDownloadChecking => '確認中…';

  @override
  String get titleDownloadSizeUnknown => 'サイズ不明';

  @override
  String get titleDownloadToUsual => '「ダウンロード」フォルダに保存されます';

  @override
  String titleDownloadToFolder(String folder) {
    return '「$folder」に保存されます';
  }

  @override
  String get titleDownloadToApp => 'SkyStream のフォルダに保存されます';

  @override
  String get titleDownloadNone => '保存できるソースがありません。';

  @override
  String get titleDownloadBegun => 'ダウンロードを開始しました';

  @override
  String titleDownloadMore(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '続けてあと $countString 話を、同じようなソースから保存します',
    );
    return '$_temp0';
  }

  @override
  String titleDownloadFirstOf(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString 話中 1 話目';
  }

  @override
  String titleDownloadsBegun(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString 話をダウンロード中',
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

    return '$totalString 話のうち $countString 話だけをダウンロードに追加できました。';
  }

  @override
  String get titleDownloadOpenSettings => 'デバイスの設定へ';

  @override
  String get titleNoEpisodesNotLinked =>
      'このアニメは TMDB に関連付けられていないため、エピソードを表示できません。';

  @override
  String get titleNoEpisodesNeedsKey => 'アプリに TMDB キーがないため、エピソードを表示できません。';

  @override
  String get titleNoEpisodesKeyRefused => 'TMDB にキーを拒否されたため、エピソードを表示できません。';

  @override
  String get titleNoEpisodesUnreachable => 'TMDB に接続できないため、エピソードを表示できません。';

  @override
  String get titleCopyOutOfReach =>
      'ダウンロードしたファイルにアクセスできません。カードやドライブは接続されていますか？';

  @override
  String get titleSelectEpisode => 'エピソードを選択';

  @override
  String get playerReasonLinkNotRenewed => 'リンクの有効期限が切れ、更新できませんでした';

  @override
  String get extFilesMissing => 'ファイルがありません';

  @override
  String get extFaultEmpty => 'アドレスまたはコードを入力してください';

  @override
  String get extFaultEmptyAddress => 'アドレスを入力してください';

  @override
  String get extFaultBadAddress => 'ウェブアドレスでもコードでもありません';

  @override
  String get extFaultNoAddress => 'ウェブアドレスではありません';

  @override
  String get extFaultUnknownCode => 'このコードのリポジトリはありません。コードを確認してください。';

  @override
  String get extFaultCodeServiceBusy =>
      'コードを照会するサービスが混み合っています。1 分後にもう一度試すか、リポジトリのアドレスを入力してください。';

  @override
  String extFaultWebPage(String what) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'このアドレスはウェブページです。アドオンのアドレスはファイルを指し、多くは manifest.json です。',
      'other': 'このアドレスはウェブページです。リポジトリのアドレスはファイルを指し、多くは末尾が .json です。',
    });
    return '$_temp0';
  }

  @override
  String extFaultNotARepository(String what) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'このアドレスにファイルはありますが、アドオンではありません',
      'other': 'このアドレスにファイルはありますが、リポジトリではありません',
    });
    return '$_temp0';
  }

  @override
  String get extFaultBroken => 'ファイルが破損しているため読み取れません。修復できるのは提供者だけです。';

  @override
  String get extFaultChangedKind =>
      'このアドレスの内容が以前と変わっています。一度削除してから、もう一度追加してください。';

  @override
  String get extFollowAgain =>
      'このアドレスは、リポジトリの一覧ではなく 1 件のリポジトリになりました。フォローを解除してから、もう一度追加してください。';

  @override
  String get extFaultEmptyList => 'インストールできるものが掲載されていません';

  @override
  String extFaultTooMany(String count) {
    return '掲載数が多すぎて、このアプリでは扱えません（最大 $count 件）';
  }

  @override
  String extFaultNoHost(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host が見つかりませんでした。接続とアドレスを確認してください。',
      'other': 'このアドレスが見つかりませんでした。アドレスと接続を確認してください。',
    });
    return '$_temp0';
  }

  @override
  String extFaultNoConnection(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host に接続できませんでした。接続を確認するか、後でもう一度お試しください。',
      'other': '接続できませんでした。接続を確認するか、後でもう一度お試しください。',
    });
    return '$_temp0';
  }

  @override
  String extFaultTimeout(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host の応答に時間がかかりすぎています。後でもう一度お試しください。',
      'other': '応答に時間がかかりすぎています。後でもう一度お試しください。',
    });
    return '$_temp0';
  }

  @override
  String extFaultInsecure(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host への接続は安全ではありません。デバイスの日付と時刻を確認してください。',
      'other': '接続が安全ではありません。デバイスの日付と時刻を確認してください。',
    });
    return '$_temp0';
  }

  @override
  String extFaultGithubProxy(String reason) {
    return '$reasonお使いの環境で GitHub がブロックされている場合は、「GitHub プロキシ」をオンにしてください。';
  }

  @override
  String get extFaultNotFound => 'このアドレスには何もありません';

  @override
  String extFaultRefused(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host がこのアプリへの応答を拒否しています',
      'other': 'このアプリへの応答が拒否されています',
    });
    return '$_temp0';
  }

  @override
  String extFaultRateLimited(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host へのアクセスが多すぎます。数分後にもう一度お試しください。',
      'other': 'アクセスが多すぎます。数分後にもう一度お試しください。',
    });
    return '$_temp0';
  }

  @override
  String extFaultServerError(String known, String host, String number) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '現在、$host で問題が発生しています（エラー $number）。後でもう一度お試しください。',
      'other': '現在、サーバーで問題が発生しています（エラー $number）。後でもう一度お試しください。',
    });
    return '$_temp0';
  }

  @override
  String extFaultTooLarge(String size) {
    return 'サイズが大きすぎて読み込めません（最大 $size）';
  }

  @override
  String get extFaultNoRoom => 'リポジトリの合計サイズが大きすぎます。先にいずれかを削除してください。';

  @override
  String get extFaultBadDownload => 'ダウンロードしたファイルが破損しています';

  @override
  String get extFaultWrongPlugin =>
      '掲載されているものとは別の拡張機能がダウンロードされたため、インストールしませんでした';

  @override
  String get extFaultNameClash => 'インストール済みの拡張機能が同じフォルダ名を使用しています';

  @override
  String get extFaultReservedName => 'このアプリが使用している名前のため、インストールできません';

  @override
  String get extFaultNoSpace => 'このデバイスに空き容量がありません';

  @override
  String get extFaultMemory => 'このデバイスで使用できるメモリでは足りません';

  @override
  String get extFaultHung => '2 回応答しなくなりました。次回のアプリ起動時に再試行します。';

  @override
  String get extFaultLoadFailed => '読み込めません';

  @override
  String extFaultLoadFailedWhy(String words) {
    return '読み込めません：$words';
  }

  @override
  String get playerPipRowOn => 'アプリを離れても、小さなウィンドウで動画の再生を続けます';

  @override
  String get playerPictureInPicture => 'ピクチャーインピクチャー';

  @override
  String get playerInPictureInPicture => 'ピクチャーインピクチャーで再生中';

  @override
  String get playerBringPictureBack => '映像をここに戻す';

  @override
  String playerSpokenLeft(String time, String length) {
    return '$length中、残り $time';
  }

  @override
  String get playerShowTimeLeft => '残り時間を表示';

  @override
  String get playerShowTimePlayed => '再生時間を表示';

  @override
  String get playerAutoplayNextTitle => '次のエピソードを自動再生';

  @override
  String get playerAutoplayNextOn => 'エピソードが終わると、次のエピソードが自動的に始まります';

  @override
  String get playerAutoplayNextOff => '次のエピソードを表示しますが、自動的には始まりません';

  @override
  String get settingsSkipFillerLine => 'アニメのアニオリ回と総集編を飛ばして再生します';

  @override
  String get playerBufferLength => 'バッファの長さ';

  @override
  String playerBufferLengthUpTo(int minutes) {
    return '最大 $minutes 分';
  }

  @override
  String get playerBufferLengthNote =>
      'バッファを長くすると、接続が不安定なときも途切れにくくなります。上限はメモリで決まるため、画質が高いほどバッファできる時間は短くなります。';

  @override
  String playerBufferLengthUpToHls(int minutes) {
    return '最大 $minutes 分、HLS 動画は最大 2 分';
  }

  @override
  String get playerDecoder => 'デコーダー';

  @override
  String get playerDecoderAutoLine => 'このデバイスに合わせて自動で選びます';

  @override
  String get playerDecoderDeviceFirst => 'デバイス優先';

  @override
  String get playerDecoderDeviceFirstLine => 'デバイスでデコードできないものは、アプリがデコードします';

  @override
  String get playerDecoderAppFirst => 'アプリ優先';

  @override
  String get playerDecoderAppFirstLine => '映像が乱れるときにお試しください。電力消費が増えます';

  @override
  String get playerDecoderDeviceOnly => 'デバイスのみ';

  @override
  String get playerDecoderDeviceOnlyLine => 'デバイスでデコードできないものは再生されません';

  @override
  String get playerDecoderAppSound => '映像はデバイス、音声はアプリ';

  @override
  String get playerDecoderAppSoundLine => '音声が出ない、または途切れるときにお試しください';

  @override
  String get playerDecoderDeviceSound => '映像はデバイス、音声はデバイス優先';

  @override
  String get playerDecoderDeviceSoundLine => 'デバイスでデコードできない音声だけ、アプリがデコードします';

  @override
  String get playerDecoderSwitchOn => 'グラフィックカードで動画をデコードし、電力を節約します';

  @override
  String get playerDecoderSwitchOff => 'プロセッサで動画をデコードします。映像が乱れるときに改善することがあります';

  @override
  String get playerNightMode => '夜間サウンド';

  @override
  String get playerNightModeLine => '小さな声を大きく、大きな音を小さくします';

  @override
  String get playerNightModeNotHls => '小さな声を大きく、大きな音を小さくします（HLS 動画を除く）';

  @override
  String get playerPassthrough => '音声パススルー';

  @override
  String get playerPassthroughAutoLine =>
      '対応するテレビやレシーバーに、Dolby などの元の音声をそのまま送ります';

  @override
  String get playerPassthroughOffLine => 'このデバイスが音声をデコードします。音が出ないときにお試しください';

  @override
  String get playerPassthroughNightMode => '夜間サウンドがオンの間は使用されません';

  @override
  String get playerPassthroughAppSound => 'アプリが音声をデコードしている間は使用されません';

  @override
  String get playerAdvanced => '詳細設定';

  @override
  String get playerToneMapping => 'トーンマッピング';

  @override
  String get playerToneMappingNote =>
      'HDR 非対応の画面での HDR 動画の表示方法です。映画が暗すぎたり白っぽかったりするときは、別の方法をお試しください。';

  @override
  String get playerDeinterlace => 'インターレース解除';

  @override
  String get playerDeinterlaceNote => 'テレビの録画で、動きのある場面に現れる細い横線を取り除きます。';

  @override
  String get playerBackgroundAudio => 'バックグラウンドで再生を続ける';

  @override
  String get playerBackgroundAudioLine => '別のアプリを開いたり画面をオフにしたりしても、動画の音声を聞けます';

  @override
  String get settingsCrashNotice => 'SkyStream が予期せず終了しました。';

  @override
  String settingsCrashNoticeWay(String settings, String section, String page) {
    return 'レポートの保存：「$settings › $section › $page」';
  }

  @override
  String get settingsCrashNoticeShare => 'レポートを共有';

  @override
  String get settingsCrashNoticeSave => 'レポートを保存…';

  @override
  String get settingsResetAlso =>
      'ダウンロードと、視聴記録サービスや Debrid のログイン情報は残ります。字幕アカウントと自分の API キーはアプリから削除されます。';

  @override
  String get settingsResetConfirm => 'リセット';

  @override
  String get settingsResetClearing => 'クリア中…';

  @override
  String get settingsResetDone => '設定、ブックマーク、履歴をクリアしました。';

  @override
  String get settingsResetRefused => 'リセットできませんでした。何も変更されていません。';

  @override
  String get settingsResetNeedsRoom => '空き容量が必要な場合があります。';

  @override
  String get settingsResetPartly => '一部をクリアできませんでした。';

  @override
  String get settingsResetAgain =>
      'SkyStream を再起動して、もう一度お試しください。空き容量が必要な場合があります。';

  @override
  String get settingsFactoryStays =>
      '完了したダウンロードはこのデバイスに残りますが、SkyStream には表示されなくなります。リセットが終わると SkyStream は終了します。もう一度開くと、最初の状態から始められます。';

  @override
  String get settingsFactorySure => '元に戻せないことを理解しました';

  @override
  String get settingsFactoryStopped =>
      'リセットを中断しました。未完了のダウンロードは削除された可能性がありますが、ほかはすべて元のままです。空き容量を増やして、もう一度お試しください。';

  @override
  String get settingsFactoryDownloads => '未完了のダウンロードを削除できませんでした。';

  @override
  String get settingsFactoryDownloadsOff =>
      'SkyStream を再起動すると、ダウンロードを再び利用できます。';

  @override
  String get settingsFactorySignIns =>
      'ログイン情報を削除できませんでした。システムのパスワード保管場所がロックされているか、応答していません。';

  @override
  String get settingsFactoryRest => '残りを削除';

  @override
  String get settingsFactoryRefused =>
      'Android がデータの削除を許可しませんでした。Android の「アプリ情報」画面で「ストレージ」を開き、データを消去してください。';

  @override
  String get settingsFactoryOpenSettings => 'アプリ情報を開く';

  @override
  String get settingsFactoryDone => '完了しました。SkyStream をもう一度開くと、最初の状態から始められます。';

  @override
  String get settingsFactoryUnfinished =>
      'SkyStream はまだすべてを削除できていません。別のアプリがファイルを開いている可能性があります。';

  @override
  String get settingsResetOnly => '設定をリセット';

  @override
  String get settingsResetOnlyLine =>
      '設定がデフォルトに戻り、一緒に保存されていたログイン情報は削除されます。ほかはすべて残ります。';

  @override
  String get settingsSearch => '設定を検索';

  @override
  String get settingsLogs => 'ログ';

  @override
  String get settingsLogsNote =>
      'アプリの最近の動作を新しい順に表示します。レポートには、最近のクラッシュとデバイスの情報も含まれます。作品名、サイト、フォルダ名が含まれる場合があります。パスワードとキーは取り除かれます。';

  @override
  String get settingsLogsEmpty => 'まだ記録はありません。';

  @override
  String get settingsReportSaveAs => '保存…';

  @override
  String get settingsReportSave => 'レポートを保存';

  @override
  String get settingsReportSaveLine => 'テキストファイルとして Download/Skystream に保存します';

  @override
  String settingsReportSaved(String file) {
    return '$file として保存しました';
  }

  @override
  String get settingsReportFailed => 'レポートを書き込めませんでした。';

  @override
  String get settingsReportNotAllowed =>
      'SkyStream にはここへの保存が許可されていません。デバイスの設定で許可してください。';

  @override
  String settingsLicenceCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'ライセンス $count 件',
    );
    return '$_temp0';
  }

  @override
  String get settingsPoweredByFlutter => 'Flutter で作られています';

  @override
  String get settingsLicencesUnread => 'ライセンスを読み取れませんでした。';

  @override
  String get settingsStorage => 'ストレージとリセット';

  @override
  String get settingsCacheNotCleared => 'キャッシュの一部をクリアできませんでした。';

  @override
  String updateYouHave(String version) {
    return '現在のバージョン：$version';
  }

  @override
  String get updateWhatsNew => '新機能';

  @override
  String get updateHide => '隠す';

  @override
  String get updateHideLine => '「戻る」で画面を隠せます。ダウンロードは続きます。';

  @override
  String updateReady(String version) {
    return 'SkyStream $version をインストールできます。';
  }

  @override
  String updateReadyWay(String settings, String about) {
    return '「$settings › $about」でインストールしてください。';
  }

  @override
  String get updateNotAllowed =>
      'SkyStream にはまだアプリのインストールが許可されていません。許可してから、もう一度お試しください。';

  @override
  String get updateNotOpened => 'インストーラーが開きませんでした。もう一度お試しください。';

  @override
  String get updateGone => 'ダウンロードしたファイルがなくなっています。もう一度ダウンロードしてください。';

  @override
  String get updateStopped => 'ダウンロードが中断されました。もう一度お試しください。';

  @override
  String get updateNoNetwork => 'アップデートをダウンロードできませんでした：ネットワーク未接続。';

  @override
  String get updateDamaged => 'ファイルが破損していました。もう一度お試しください。';

  @override
  String updateNoRoom(String size) {
    return '空き容量が足りません。アップデートには $size が必要です。';
  }

  @override
  String get updateNoFile => 'このリリースには、このデバイス用のファイルがありません。';

  @override
  String get updateOpenPage => 'リリースページを開く';

  @override
  String updateUpToDate(String when) {
    return '最新です · 最終確認：$when';
  }

  @override
  String updateIsAvailable(String version) {
    return 'SkyStream $version を利用できます';
  }

  @override
  String updateComing(String percent) {
    return 'ダウンロード中 · $percent';
  }

  @override
  String get updateReadyLine => 'インストールできます';

  @override
  String get updateChecking => '確認中…';

  @override
  String get updateNeverChecked => '未確認';

  @override
  String get updateCheckNoNetwork => '確認できませんでした：ネットワーク未接続';

  @override
  String get updateCheckNoAnswer => '確認できませんでした：GitHub から応答がありません';

  @override
  String get updateCheckTooMany => '確認できませんでした：リクエストが多すぎます。後でもう一度お試しください。';

  @override
  String get updateCheckUnread => '確認できませんでした：GitHub の応答を読み取れません';

  @override
  String get providersAllOff => 'プロバイダーがすべて無効になっています';

  @override
  String get providersAllOffBody => '「拡張機能」でプロバイダーを有効にしてください。';

  @override
  String get playerKeepRunningChannel => '別のプレイヤーでのトレント再生';

  @override
  String get playerKeepRunningTitle => 'SkyStream は動作を続けています';

  @override
  String get playerKeepRunningText =>
      '別のプレイヤーの動画はここから送信されています。「停止」を選ぶと、別のプレイヤーでも止まります。';

  @override
  String get playerKeepRunningStop => '停止';

  @override
  String extFaultOtherSystem(String what, String system, String page) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'これは $system のアドオンです。「$page」で追加してください。',
      'other': 'これは $system のリポジトリです。「$page」で追加してください。',
    });
    return '$_temp0';
  }

  @override
  String get extHubChecking => '確認中…';

  @override
  String extHubCheckingOf(int done, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: 'リポジトリ $done/$total を確認中…',
      one: '$total 件のリポジトリを確認中…',
    );
    return '$_temp0';
  }

  @override
  String extHubUpdating(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 個のプロバイダーを更新中…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOffline => 'オフライン · インストール済みは利用可';

  @override
  String extHubAttention(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 件対応が必要',
    );
    return '$_temp0';
  }

  @override
  String extHubNotCheckedOne(String name) {
    return '$name を確認できませんでした';
  }

  @override
  String extHubNotCheckedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 件のリポジトリを確認できませんでした',
    );
    return '$_temp0';
  }

  @override
  String extHubUpdated(int count) {
    return '$count 個更新済み';
  }

  @override
  String get extHubUpToDate => '最新です';

  @override
  String get extHubAutomatic => '自動で更新されます';

  @override
  String get extNotChecked => '未確認';

  @override
  String extChecked(String when) {
    return '最終確認：$when';
  }

  @override
  String get extAgoNow => 'たった今';

  @override
  String extAgoMinutes(int count) {
    return '$count 分前';
  }

  @override
  String extAgoHours(int count) {
    return '$count 時間前';
  }

  @override
  String extAgoDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 日前',
    );
    return '$_temp0';
  }

  @override
  String get extRowInstalling => 'インストール中…';

  @override
  String extRowUpdatingTo(String version) {
    return '$version に更新中…';
  }

  @override
  String get extRowUpdating => '更新中…';

  @override
  String get extRowRemoving => '削除中…';

  @override
  String get extRowLoading => '読み込み中…';

  @override
  String get extRowInstallFailed => 'インストールできませんでした';

  @override
  String extRowUpdateFailedTo(String version) {
    return '$version に更新できませんでした';
  }

  @override
  String get extRowUpdateFailed => '更新できませんでした';

  @override
  String get extRowRemoveFailed => '削除できませんでした';

  @override
  String extRowUpdatedTo(String version) {
    return '$version に更新しました';
  }

  @override
  String get extRowUpdated => '更新しました';

  @override
  String get extRowRemoved => '削除しました';

  @override
  String extRowNewer(String version) {
    return 'バージョン $version を利用できます';
  }

  @override
  String extCheckRunning(String host) {
    return '$host で認証中…';
  }

  @override
  String extCheckUnreachable(String host) {
    return '$host に接続できませんでした';
  }

  @override
  String extCheckBlocked(String host) {
    return '$host がこのアプリをブロックしています';
  }

  @override
  String extCheckElsewhere(String host) {
    return '$host から別のサイトに転送されます';
  }

  @override
  String extCheckNotCleared(String host) {
    return '$host の認証がまだ必要です';
  }

  @override
  String get extCheckOutdated => '新しい Android System WebView が必要です';

  @override
  String extCheckRefused(String host) {
    return '$host がまだこのアプリを拒否しています';
  }

  @override
  String extCheckKeepsAsking(String host) {
    return '$host が繰り返し認証を求めています';
  }

  @override
  String get extInstallCopy => 'こちらに切り替え';

  @override
  String extInstallNamed(String name) {
    return '$name をインストール';
  }

  @override
  String extInstallCopyNamed(String name) {
    return 'こちらの $name に切り替え';
  }

  @override
  String get extNotInAnyRepository => 'どのリポジトリにもありません';

  @override
  String get extBadgeDown => '利用不可';

  @override
  String get extBadgeSlow => '低速';

  @override
  String get extBadgeBeta => 'ベータ版';

  @override
  String get extBadgeNew => '新着';

  @override
  String extCountProviders(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'プロバイダー $countString 個',
    );
    return '$_temp0';
  }

  @override
  String extCountInstalled(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString 個インストール済み';
  }

  @override
  String extCountNew(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '新着 $countString 個';
  }

  @override
  String get extRepoEmpty => '掲載なし';

  @override
  String get extRepoFailed => '読み込めませんでした';

  @override
  String extRepoFrom(String name) {
    return '追加元：$name';
  }

  @override
  String extCollectionFollows(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString 件のリポジトリをフォロー中',
    );
    return '$_temp0';
  }

  @override
  String get extSectionListed => 'リポジトリ内';

  @override
  String extSearchHint(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'プロバイダーを検索（$countString）',
      zero: 'プロバイダーを検索',
    );
    return '$_temp0';
  }

  @override
  String extNoMatch(String query) {
    return '「$query」に一致するプロバイダーはありません';
  }

  @override
  String get extNothingInstalled =>
      'まだ何もインストールされていません。下のリポジトリを開いて、プロバイダーをインストールしてください。';

  @override
  String get extFirstRunTitle => 'プロバイダーを入手するには、リポジトリを追加してください';

  @override
  String get extFirstRunBody =>
      'リポジトリには、インストールできるプロバイダーが掲載されています。アドレスを貼り付けるか、コードを入力してください。';

  @override
  String get extAddRepository => 'リポジトリを追加';

  @override
  String get refreshRepository => '再読み込み';

  @override
  String extensionSystemOff(String system) {
    return '$system は無効になっています';
  }

  @override
  String extFormSubtitle(String version) {
    return '設定 · バージョン $version';
  }

  @override
  String get extFormProviders => 'プロバイダー';

  @override
  String get extFormNoneOn => '有効なプロバイダーがありません';

  @override
  String get extFormAddress => 'ウェブサイトのアドレス';

  @override
  String get extFormAddressOwn => '拡張機能の標準アドレス';

  @override
  String get extFormAddressOther => '別のアドレス…';

  @override
  String get extFormNothing => '設定できる項目はありません。';

  @override
  String get extFormSwitchOn => '有効にすると、すべての設定が表示されます。';

  @override
  String get extFormNotRunning => '拡張機能が現在動作していません';

  @override
  String get extFormReading => '設定を読み取り中…';

  @override
  String extFormMissing(String reason) {
    return '一部の設定が表示されていない可能性があります：$reason';
  }

  @override
  String get extFormDiscardTitle => '変更を破棄しますか？';

  @override
  String get extFormDiscard => '破棄';

  @override
  String get extFormKeepEditing => '編集を続ける';

  @override
  String get extFormNotSaved => '保存できませんでした。変更内容はここに残っています。もう一度お試しください。';

  @override
  String get extFormNoRoom =>
      'デバイスの空き容量が足りないため、保存できませんでした。変更内容はここに残っています。空き容量を増やしてから、もう一度保存してください。';

  @override
  String get extFormSaved => '設定を保存しました';

  @override
  String extFormProvidersOff(int off, int all) {
    String _temp0 = intl.Intl.pluralLogic(
      off,
      locale: localeName,
      other: 'プロバイダー $all 個のうち $off 個が無効',
    );
    return '$_temp0';
  }

  @override
  String extSwapUnknown(String version, String repoName) {
    return '現在の拡張機能の代わりに、$repoName のバージョン $version をインストールします。以後の更新は $repoName からのみ取得します。';
  }

  @override
  String extSwapKeeps(String repoName) {
    return 'この拡張機能で設定した内容は、パスワードも含めて現在の拡張機能のものとして残り、元の拡張機能に戻すと再び使えます。新しくインストールする拡張機能は、初期状態から始まります。$repoName を信頼できる場合にのみインストールしてください。';
  }

  @override
  String playerGoOnFrom(String time) {
    return '$time から再開';
  }

  @override
  String playerGoOnFromOtherDevice(String time) {
    return '別のデバイスで停止した $time から再開';
  }

  @override
  String extInstallFrom(String name) {
    return '$name からインストール';
  }

  @override
  String get extDetailUpdatesFrom => '更新元';

  @override
  String get extDetailAlsoIn => 'ほかの掲載先';

  @override
  String extDetailVersionNewer(String version, String newer) {
    return '$version（$newer を利用可能）';
  }

  @override
  String get extDetailAuthors => '作者';

  @override
  String get extDetailLanguages => '言語';

  @override
  String get extDetailTypes => '種類';

  @override
  String get extDetailSize => 'サイズ';

  @override
  String get extDetailPackage => 'パッケージ ID';

  @override
  String get extDetailUnlisted => '引き続き動作しますが、今後は更新されません';

  @override
  String extDetailUndo(String name) {
    return '元に戻すには、$name からもう一度インストールしてください';
  }

  @override
  String extRemoveBody(String name) {
    return '$name のブックマークは残ります。この拡張機能で設定した内容は、パスワードも含め、設定を削除するまでこのデバイスに残ります。';
  }

  @override
  String get extForget => '設定を削除';

  @override
  String extForgetTitle(String name) {
    return '$name の設定を削除しますか？';
  }

  @override
  String get extForgetBody =>
      'この拡張機能がこのデバイスに保存した内容は、パスワードも含めてすべて削除されます。もう一度インストールすると、初期状態から始まります。';

  @override
  String extForgotten(String name) {
    return '$name の設定を削除しました';
  }

  @override
  String extToastInstalled(String name) {
    return '$name をインストールしました';
  }

  @override
  String extToastUpdated(String name) {
    return '$name を更新しました';
  }

  @override
  String extToastInstallFailed(String name) {
    return '$name をインストールできませんでした';
  }

  @override
  String extToastUpdateFailed(String name) {
    return '$name を更新できませんでした';
  }

  @override
  String extToastRemoveFailed(String name) {
    return '$name を削除できませんでした';
  }

  @override
  String extRemoveRepoGoes(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'リポジトリと、このリポジトリからインストールした $countString 個のプロバイダーを削除します。',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveRepoOnly => 'リポジトリを削除します。';

  @override
  String get extRemoveRepoNothing => 'このリポジトリからインストールしたものはありません。';

  @override
  String extRemoveRepoMoves(int count, String name) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString 個のプロバイダーは残り、以後は $name から更新を取得します。',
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
      other: '$countString 個のプロバイダーは残りますが、今後は更新されません。',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveRepoSettings => '削除される分の設定は、パスワードも含めてこのデバイスに残ります。';

  @override
  String extRemoveRepoUnfollows(String name) {
    return '$name のフォローを解除します。';
  }

  @override
  String get extRemoveRepoChanged => '確認中に内容が変わりました。';

  @override
  String extSwapRemoved(String version, String repoName) {
    return '$repoName のバージョン $version をインストールします。以後の更新は $repoName からのみ取得します。';
  }

  @override
  String extSwapLeft(String repoName) {
    return '削除した拡張機能がこのデバイスに残した内容は、パスワードも含めて、新しくインストールする拡張機能からは読み取れません。$repoName を信頼できる場合にのみインストールしてください。';
  }

  @override
  String get debrid => 'Debrid';

  @override
  String get debridAbout => 'トレントを、Debrid サービスを通じて直リンクで再生します。';

  @override
  String get debridNotPremium => 'プレミアムアカウントではありません';

  @override
  String debridCodeRefused(String service) {
    return '$service でキーが使えなくなりました';
  }

  @override
  String get debridCodeUnread => '現在、保存済みのキーを読み取れません';

  @override
  String get debridStoreUnread => '現在、安全な保存領域を読み取れません';

  @override
  String get debridService => 'サービス';

  @override
  String get debridCode => 'キー';

  @override
  String get debridShowCode => 'キーを表示';

  @override
  String debridCodeFrom(String page) {
    return '$page からコピーしてください。';
  }

  @override
  String debridCodeNeeded(String service) {
    return '$service のキーを入力してください。';
  }

  @override
  String debridCodeNeededUnread(String service) {
    return '$service のキーを入力してください。現在、保存済みのキーは読み取れません。';
  }

  @override
  String get debridCodeSaved => 'キーは保存済みです。';

  @override
  String get debridReplace => '変更';

  @override
  String debridCodeWrong(String service) {
    return '$service によると、このキーは正しくありません。アカウントページからもう一度コピーしてください。';
  }

  @override
  String debridNoAnswer(String service) {
    return '$service から時間内に応答がありませんでした。';
  }

  @override
  String get debridOffline => 'オフラインのようです。';

  @override
  String debridTrouble(String service) {
    return '現在、$service で問題が発生しています。';
  }

  @override
  String debridTooMany(String service) {
    return '$service へのリクエストが多すぎます。1 分ほどお待ちください。';
  }

  @override
  String debridBlocked(String service) {
    return '$service がこのネットワークを拒否しています。VPN または ISP が原因の可能性があります。';
  }

  @override
  String debridLocked(String service) {
    return '$service がこのアカウントをロックしました。';
  }

  @override
  String debridSays(String service, String message) {
    return '$service からのメッセージ：$message';
  }

  @override
  String debridAnswerUnread(String service) {
    return '$service からの応答を SkyStream で読み取れませんでした。後でもう一度お試しください。';
  }

  @override
  String get debridNotSaved => 'キーを保存できませんでした。ディスクがいっぱいではありませんか？';

  @override
  String get debridNotDeleted => 'キーを削除できませんでした。ディスクがいっぱいではありませんか？';

  @override
  String get debridCodeUnreadNote =>
      '現在、保存済みのキーを読み取れません。読み取れるようになるまで、Debrid はオフになります。';

  @override
  String get debridStoreUnreadNote =>
      '現在、安全な保存領域を読み取れません。保存済みのキーがある場合、読み取れるようになるまで使用できません。';

  @override
  String get debridDisconnectBody =>
      '保存済みのキーが削除されます。再び連携するには、キーをもう一度入力する必要があります。';

  @override
  String get libraryReasonDebridSignIn => 'Debrid サービスにログインしてください';

  @override
  String get libraryReasonDebridAccount => 'Debrid アカウントでは現在これ以上ダウンロードできません';

  @override
  String get libraryReasonDebridFetch => 'Debrid サービスがこのファイルを取得できませんでした';

  @override
  String get libraryDebridFetches => 'Debrid サービスがこのファイルを取得中です';

  @override
  String get libraryNoticeOpen => '続けるには SkyStream を開いてください。';

  @override
  String libraryNoticeCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString 件のダウンロード',
    );
    return '$_temp0';
  }

  @override
  String libraryNoticeFinishedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 件のダウンロードが完了しました',
    );
    return '$_temp0';
  }

  @override
  String libraryNoticeStoppedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 件のダウンロードが停止しました',
    );
    return '$_temp0';
  }

  @override
  String get libraryNoticeNoMemory => 'このデバイスの空きメモリが増えるのを待っています';

  @override
  String extInstallAll(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'すべてインストール（$countString）';
  }

  @override
  String get extAllInstalled => 'すべてインストール済み';

  @override
  String get extStop => '中止';

  @override
  String extInstallingOf(int at, int total) {
    final intl.NumberFormat atNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String atString = atNumberFormat.format(at);
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return 'インストール中 $atString/$totalString…';
  }

  @override
  String extCountFailed(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString 個失敗';
  }

  @override
  String get extInstallStopped => '中止しました';

  @override
  String extCountElsewhere(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString 個は別のリポジトリからインストール済み',
    );
    return '$_temp0';
  }

  @override
  String extInstalledFrom(String name) {
    return '$name からインストール済み';
  }

  @override
  String get extStopFollowing => 'フォローを解除';

  @override
  String extStopFollowingAsk(String name) {
    return '$name のフォローを解除しますか？';
  }

  @override
  String get extStopFollowingBody =>
      '追加されたリポジトリと拡張機能は残ります。今後新しく掲載されるリポジトリは追加されません。';

  @override
  String get extCollectionBrought => '追加されたリポジトリ';

  @override
  String extCollectionMissing(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'ほかに $count 件掲載されていますが、追加されていません。',
    );
    return '$_temp0';
  }

  @override
  String get extCollectionBroughtNone => '掲載されているリポジトリは 1 件も追加されていません。';

  @override
  String get extAddHelp => 'アドレスを貼り付けるか、コードを入力してください。';

  @override
  String get extAddField => 'リポジトリのアドレスまたはコード';

  @override
  String get extAddPaste => '貼り付け';

  @override
  String get extAddNothingToPaste => '貼り付けるテキストがありません';

  @override
  String get extAddAdd => '追加';

  @override
  String get extAddAdding => '追加中…';

  @override
  String extAddReading(int done, int total) {
    return 'リポジトリ $done/$total…';
  }

  @override
  String extAddOpenPage(String page) {
    return '「$page」を開く';
  }

  @override
  String extAddAdded(String name, String what) {
    return '$name を追加しました · $what';
  }

  @override
  String extAddAddedNamed(String name) {
    return '$name を追加しました';
  }

  @override
  String extAddFollowed(int count, String name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$name から $count 件のリポジトリを追加しました',
    );
    return '$_temp0';
  }

  @override
  String extAddFollowedSome(int count, int total, String name) {
    return '$name のリポジトリ $total 件のうち $count 件を追加しました';
  }

  @override
  String extAddAlready(String name) {
    return '追加済みです · $name';
  }

  @override
  String get extSettingsNeedsAttention => '設定、対応が必要';

  @override
  String extNewsUpdatedOne(String name) {
    return '$name を更新しました';
  }

  @override
  String extNewsUpdatedTwo(String first, String second) {
    return '$first と $second を更新しました';
  }

  @override
  String extNewsUpdated(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 個のプロバイダーを更新しました',
    );
    return '$_temp0';
  }

  @override
  String extNewsFreshOne(String name) {
    return '新しいプロバイダー：$name';
  }

  @override
  String extNewsFreshTwo(String first, String second) {
    return '新しいプロバイダー：$first、$second';
  }

  @override
  String extNewsFresh(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '新しいプロバイダー $count 個',
    );
    return '$_temp0';
  }

  @override
  String extNewsUpdatedExtensions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 個の拡張機能を更新しました',
    );
    return '$_temp0';
  }

  @override
  String extNewsFreshOneExtension(String name) {
    return '新しい拡張機能：$name';
  }

  @override
  String extNewsFreshTwoExtensions(String first, String second) {
    return '新しい拡張機能：$first、$second';
  }

  @override
  String extNewsFreshExtensions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '新しい拡張機能 $count 個',
    );
    return '$_temp0';
  }

  @override
  String extSwapMayKeep(String repoName) {
    return 'この拡張機能の設定がどのリポジトリのものか不明なため、新しくインストールする拡張機能が、その設定をパスワードも含めて読み取る可能性があります。$repoName を信頼できる場合にのみインストールしてください。';
  }

  @override
  String extSwapGets(String repoName) {
    return 'この拡張機能で設定した内容は、パスワードも含めて $repoName の拡張機能のものだったため、新しくインストールする拡張機能に引き継がれます。$repoName を信頼できる場合にのみインストールしてください。';
  }

  @override
  String extSwapKeepsFor(String source, String repoName) {
    return 'この拡張機能で設定した内容は、パスワードも含めて $source の拡張機能用に保存されています。新しくインストールする拡張機能からは読み取れません。$repoName を信頼できる場合にのみインストールしてください。';
  }

  @override
  String extSwapGoesBack(String repoName) {
    return 'この拡張機能で設定した内容は、パスワードも含めて現在の拡張機能に残ります。新しくインストールする拡張機能には、以前 $repoName の拡張機能で設定した内容が戻ります。$repoName を信頼できる場合にのみインストールしてください。';
  }

  @override
  String extKeptFrom(String source) {
    return '$source の拡張機能で設定した内容が残っています。現在の拡張機能からは読み取れません。';
  }

  @override
  String get extKeptOld =>
      'この拡張機能の以前の設定が残っていますが、どのリポジトリのものか不明です。現在の拡張機能からは読み取れません。';

  @override
  String get extKeptUse => 'ここで使う';

  @override
  String extKeptUseFrom(String source) {
    return '$source の設定を使う';
  }

  @override
  String get extKeptUseOld => '以前の設定を使う';

  @override
  String extKeptTitle(String name) {
    return '$name のこの設定をここで使いますか？';
  }

  @override
  String extKeptBody(String name, String source, String repoName) {
    return 'ここで使うと、$source の拡張機能で設定した内容を、現在の $name がパスワードも含めて読み取れるようになり、現在の $name で設定した内容は削除されます。$repoName を信頼できる場合にのみ実行してください。';
  }

  @override
  String extKeptBodyOld(String name, String repoName) {
    return 'この設定がどのリポジトリのものか不明です。ここで使うと、現在の $name がこの設定をパスワードも含めて読み取れるようになり、現在の $name で設定した内容は削除されます。$repoName を信頼できる場合にのみ実行してください。';
  }

  @override
  String extKeptUsed(String name) {
    return '$name で設定を使用中です';
  }

  @override
  String get titleChannelDetails => 'チャンネルの詳細';

  @override
  String playerQualityLowered(String quality, String better) {
    return '画質を $quality に下げました。$better はこのデバイスには負荷が高すぎます。';
  }

  @override
  String get titleDownloadByDebrid => 'Debrid サービスがこのファイルを取得します';

  @override
  String get titleDownloadAllByDebrid => 'Debrid サービスがこれらのエピソードを取得します';

  @override
  String titleDebridRefused(String service) {
    return '$service のキーが無効です';
  }

  @override
  String titleDebridRefusedWay(
    String settings,
    String accounts,
    String debrid,
  ) {
    return '「$settings › $accounts › $debrid」で再入力してください。';
  }

  @override
  String extRowMoved(String name) {
    return '今後の更新元：$name';
  }

  @override
  String get extAboutProvider => 'このプロバイダーについて';

  @override
  String extHubPaused(String system) {
    return '$system が無効の間は更新されません';
  }

  @override
  String get extNuvioSwitch => 'Nuvio スクレイパー';

  @override
  String get extNuvioOn => 'ほかの拡張機能とあわせて、映画やドラマのソースを検索します。';

  @override
  String get extNuvioOff => '無効：スクレイパーではソースを検索しません。何も削除されません。';

  @override
  String get extLeftForgetOne => '設定を削除';

  @override
  String get extLeftForget => '設定を削除';

  @override
  String extLeftBehind(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString 個のプロバイダーの設定が残っています',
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
      other: '$countString 個分の設定が残っています',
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
      other: '$countString 個のプロバイダーの設定を削除しますか？',
    );
    return '$_temp0';
  }

  @override
  String get extLeftBody => 'パスワードも削除されます。この操作は元に戻せません。';

  @override
  String extLeftForgotten(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString 個のプロバイダーの設定を削除しました',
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
      other: '$countString 個のプロバイダーの設定を削除できませんでした',
    );
    return '$_temp0';
  }

  @override
  String get extLeftNone => '削除する設定は残っていません';

  @override
  String extHubUpdatingExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString 個の拡張機能を更新中…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineExtensions => 'オフライン · インストール済みは利用可';

  @override
  String get extHubAutomaticExtensions => '自動で更新されます';

  @override
  String extCountExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '拡張機能 $countString 個',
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
      other: '拡張機能を検索（$countString）',
      zero: '拡張機能を検索',
    );
    return '$_temp0';
  }

  @override
  String extNoMatchExtensions(String query) {
    return '「$query」に一致する拡張機能はありません';
  }

  @override
  String get extNothingInstalledExtensions =>
      'まだ何もインストールされていません。下のリポジトリを開いて、拡張機能をインストールしてください。';

  @override
  String get extFirstRunExtensionsTitle => '拡張機能を入手するには、リポジトリを追加してください';

  @override
  String get extFirstRunExtensionsBody =>
      'リポジトリには、インストールできる拡張機能が掲載されています。アドレスを貼り付けるか、コードを入力してください。';

  @override
  String extRemoveRepoGoesExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'リポジトリと、このリポジトリからインストールした $countString 個の拡張機能を削除します。',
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
      other: '$countString 個の拡張機能は残りますが、今後は更新されません。',
    );
    return '$_temp0';
  }

  @override
  String get extAboutExtension => 'この拡張機能について';

  @override
  String get extAboutScraper => 'このスクレイパーについて';

  @override
  String extRemoveBodyBookmarks(String name) {
    return '$name のブックマークは残ります。';
  }

  @override
  String get extAddHelpLink =>
      'アドレスや cloudstreamrepo:// リンクを貼り付けるか、コードを入力してください。';

  @override
  String get extAddsRepositories => 'リポジトリを追加する拡張機能';

  @override
  String extNamesAndMore(String names, int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$names、ほか $countString 個';
  }

  @override
  String extRowNewerPaused(String version, String system) {
    return 'バージョン $version の準備ができました。$system を有効にするとインストールされます。';
  }

  @override
  String extAddedBy(String name) {
    return '$name により追加';
  }

  @override
  String extOpenSite(String host) {
    return '$host を開く';
  }

  @override
  String extSupportCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'メッセージ（$countString）';
  }

  @override
  String get extWindowOpening => '設定を開いています…';

  @override
  String get extWindowOpeningMessages => 'メッセージを開いています…';

  @override
  String get extWindowNone => '設定ウィンドウはなくなりました';

  @override
  String get extWindowNoMessages => 'メッセージはもうありません';

  @override
  String get extWindowNotOpened => '拡張機能のウィンドウを開けませんでした';

  @override
  String get extWindowApplying => '設定を適用中…';

  @override
  String get extWindowApplied => '設定を適用しました';

  @override
  String get extWindowNotApplied => '保存しましたが、現在読み込めません';

  @override
  String get extWindowStopped => '拡張機能のウィンドウが停止しました';

  @override
  String extWhy(String what, String why) {
    return '$what：$why';
  }

  @override
  String get libraryOnlyOneHere => 'このデバイスはメモリが少ないため、1 つだけ使用します';

  @override
  String get extFormPassword => 'パスワード保存済み';

  @override
  String get extFormPasswordShut => 'パスワードは保存済みですが、現在読み取れません';

  @override
  String get extFormPasswordLost => '保存済みのパスワードを読み取れなくなりました';

  @override
  String get extFormPasswordReplace => '変更';

  @override
  String get extFormPasswordRemove => '削除';

  @override
  String get extFormPasswordGoes => '保存すると削除されます';

  @override
  String get extFormPasswordEmpty => '保存済みのパスワードをそのまま使うには、空欄にしてください。';

  @override
  String get extFormNoNumber => '数値ではありません';

  @override
  String get extFormNotChosen => '未選択';

  @override
  String get extFormDefaults => 'デフォルトを使用';

  @override
  String get extFormShut =>
      'このデバイスの安全な保存領域が応答しないため、現在、保存済みのパスワードを読み取れません。読み取れるようになるまで、このスクレイパーは動作しません。';

  @override
  String get extFormLost =>
      '保存済みの設定の一部を、このデバイスで読み取れなくなりました。もう一度入力して保存するまで、このスクレイパーは動作しません。';

  @override
  String get extFormKeyShut =>
      'このデバイスの安全な保存領域が応答しないため、保存できませんでした。変更内容はここに残っています。もう一度お試しください。「このまま保存」を選ぶこともできますが、その場合は、スクレイパー用に保存したほかのパスワードをすべて再入力する必要があります。';

  @override
  String get extFormUnread => '現在、保存済みの設定を読み取れません。設定は保持されています。';

  @override
  String extFormNoFields(String reason) {
    return '$reason。保存済みの設定は保持されています。';
  }

  @override
  String extCountScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'スクレイパー $countString 個',
    );
    return '$_temp0';
  }

  @override
  String extCountOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString 個有効';
  }

  @override
  String extCountGone(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString 個掲載終了';
  }

  @override
  String get extNotCheckedNow => '未確認';

  @override
  String extSearchHintScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'スクレイパーを検索（$countString）',
      zero: 'スクレイパーを検索',
    );
    return '$_temp0';
  }

  @override
  String extNoMatchScrapers(String query) {
    return '「$query」に一致するスクレイパーはありません';
  }

  @override
  String get extNothingOn => '有効なスクレイパーがありません。下のリポジトリを開いて、スクレイパーを有効にしてください。';

  @override
  String get extFirstRunScrapersTitle => 'スクレイパーを入手するには、リポジトリを追加してください';

  @override
  String get extFirstRunScrapersBody =>
      'リポジトリには、有効にできるスクレイパーが掲載されています。リポジトリのアドレスを貼り付けてください。';

  @override
  String extHubUpdatingScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString 個のスクレイパーを更新中…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineScrapers => 'オフライン · スクレイパーに変更なし';

  @override
  String get extHubAutomaticScrapers => '自動で更新されます';

  @override
  String get extTest => 'テスト';

  @override
  String get extTesting => 'テスト中…';

  @override
  String extTestSources(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'ソース $countString 件',
    );
    return '$_temp0';
  }

  @override
  String extTestHeight(String height) {
    return '最大 ${height}p';
  }

  @override
  String get extTestNone => 'テスト用作品のソースが見つかりませんでした';

  @override
  String get extTestNoneWhy => '小規模なサイトや特定地域向けのサイトのスクレイパーでは、単に作品がないだけの場合もあります';

  @override
  String get extTestFailed => 'テストに失敗しました';

  @override
  String extTestFailedWhy(String reason) {
    return 'テストに失敗しました：$reason';
  }

  @override
  String get extPasswordMissing => 'パスワードがありません';

  @override
  String get extPasswordMissingWhy =>
      '保存済みのパスワードをこのデバイスで読み取れません。このスクレイパーの設定でもう一度入力してください。';

  @override
  String extLeftOut(String name) {
    return '$name と同時には使用できません';
  }

  @override
  String get extLeftOutWhy =>
      '有効にできるのは 2 つのうち 1 つだけです。こちらを使うには、もう一方を無効にする必要があります';

  @override
  String get extBadgeOffByDefault => '初期設定で無効';

  @override
  String get extBadgeLimited => '限定的';

  @override
  String get extBadgeNotHere => 'デバイス非対応';

  @override
  String get extMarkOffByDefault => '作者の設定により、有効にするまで無効になっています';

  @override
  String get extMarkLimited => '作者によると、見つかるソースは少なめです';

  @override
  String get extMarkNotHere => '別の種類のデバイス向けに作られているため、このデバイスでは有効にできません';

  @override
  String get extDetailFormats => '形式';

  @override
  String get extTurnAllOn => 'すべて有効にする';

  @override
  String get extTurnAllOff => 'すべて無効にする';

  @override
  String extTurnedOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString 個のスクレイパーを有効にしました',
      zero: 'すでにすべて有効です',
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
      other: '$countString 個のスクレイパーを無効にしました',
      zero: 'すでにすべて無効です',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveScrapers =>
      'このリポジトリのスクレイパーは、設定やパスワードも含めてこのデバイスから削除されます。別のリポジトリのスクレイパーも使用している設定は残ります。';

  @override
  String extRemoveScrapersOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'このリポジトリのスクレイパーのうち、$countString 個が有効です。',
      zero: 'このリポジトリに有効なスクレイパーはありません。',
    );
    return '$_temp0';
  }

  @override
  String get extAddHelpAddress => 'Nuvio リポジトリのマニフェストのアドレスを貼り付けてください。';

  @override
  String get extAddFieldAddress => 'リポジトリのアドレス';

  @override
  String get libraryFolderLost =>
      'SkyStream のフォルダに保存されます。以前のダウンロードフォルダは使用できなくなりました。';

  @override
  String migrationPartFailed(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': '設定を引き継げませんでした。',
      'secrets': 'ログイン情報を引き継げませんでした。',
      'history': '視聴履歴を引き継げませんでした。',
      'library': 'ブックマークを引き継げませんでした。',
      'downloads': 'ダウンロードを引き継げませんでした。',
      'extensionData': '拡張機能が保存したデータを引き継げませんでした。',
      'extensions': '拡張機能を引き継げませんでした。',
      'other': 'ライブラリの一部を引き継げませんでした。',
    });
    return '$_temp0';
  }

  @override
  String get migrationPartHint => 'もう一度試すか、この部分をスキップしてください。データはこのデバイスに残ります。';

  @override
  String migrationStoppedAt(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': '設定の処理中に停止しました。',
      'secrets': 'ログイン情報の処理中に停止しました。',
      'history': '視聴履歴の処理中に停止しました。',
      'library': 'ブックマークの処理中に停止しました。',
      'downloads': 'ダウンロードの処理中に停止しました。',
      'extensionData': '拡張機能が保存したデータの処理中に停止しました。',
      'extensions': '拡張機能の処理中に停止しました。',
      'other': 'ライブラリの一部の処理中に停止しました。',
    });
    return '$_temp0もう一度試すか、この部分をスキップしてください。データはこのデバイスに残ります。';
  }

  @override
  String get migrationStoppedAgain => 'もう一度試すか、残りをスキップしてください。データはこのデバイスに残ります。';

  @override
  String get migrationNoRoom => 'このデバイスに空き容量がありません。';

  @override
  String get migrationNoRoomHint =>
      '空き容量を増やして、もう一度お試しください。このまま SkyStream を開いた場合は、次回の起動時に再試行します。';

  @override
  String get migrationNoRoomOnly => '空き容量を増やして、もう一度お試しください。';

  @override
  String get migrationNotRead => 'ライブラリの更新が完了しませんでした。';

  @override
  String get migrationNotReadHint =>
      'もう一度お試しください。このまま SkyStream を開いた場合は、次回の起動時に再試行します。';

  @override
  String get migrationTryAgain => '再試行';

  @override
  String get migrationContinue => 'ここをスキップ';

  @override
  String get migrationContinueRest => '残りをスキップ';

  @override
  String get migrationNotNow => '後で';

  @override
  String get importNewsTitle => '旧バージョンから一部のデータを引き継げませんでした';

  @override
  String importNewsPart(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': '設定',
      'secrets': 'ログイン情報',
      'history': '視聴履歴',
      'library': 'ブックマーク',
      'downloads': 'ダウンロード',
      'extensionData': '拡張機能が保存したデータ',
      'extensions': '拡張機能',
      'other': 'ライブラリの一部',
    });
    return '$_temp0';
  }

  @override
  String importNewsStays(String settings, String app) {
    return '旧バージョンのデータはこのデバイスに残っています。今もう一度試すか、後で「$settings › $app」から試してください。';
  }

  @override
  String importNewsExtensions(int count, String settings) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '「$settings」で $count 個の拡張機能を再インストールする必要があります',
    );
    return '$_temp0。';
  }

  @override
  String importNewsSignIns(String settings, String accounts) {
    return '以前、視聴記録サービスにログインしていた場合は、「$settings › $accounts」で再度ログインしてください。';
  }

  @override
  String get homeNoPageBody =>
      'ホームに表示するページを持つ拡張機能がありません。「探索」または「検索」で作品を探してください。';

  @override
  String get extAddonsTitle => '追加したアドオン';

  @override
  String get extAddonsOrder => 'この順番で検索します。作品の詳細は、最初に提供できたアドオンのものを使用します。';

  @override
  String get extAddonsNone => 'アドオンはまだありません。アドレスで追加するか、下から選択してください。';

  @override
  String get extAddonLink => 'アドオンのリンク';

  @override
  String get extAddonHelp =>
      'アドオンのアドレスまたは stremio:// リンクを貼り付けてください。ウェブサイトで設定した場合は、「Install」ボタンのリンクをコピーしてください。';

  @override
  String get extAddonCatalogs => 'カタログ';

  @override
  String extAddonAnswered(String when) {
    return '応答あり（$when）';
  }

  @override
  String extAddonNoAnswer(String when, String reason) {
    return '応答なし（$when）：$reason';
  }

  @override
  String get extAddonNeedsSetup => '未設定';

  @override
  String get extAddonOffHelps => '無効です。ほかのアドオンへの詳細情報と検索の提供は続きます。';

  @override
  String get extAddonSetUp => 'サイトで設定';

  @override
  String extAddonSetUpNamed(String name) {
    return 'サイトで $name を設定';
  }

  @override
  String extAddonSetUpElsewhere(String host) {
    return 'スマートフォンまたはパソコンで $host を開いて設定し、表示されたリンクを追加してください。';
  }

  @override
  String get extAddonConfigure => 'ブラウザで設定';

  @override
  String get extAddonAgain => '再追加';

  @override
  String extAddonAgainNamed(String name) {
    return '$name を再追加';
  }

  @override
  String extAddonPriority(int place, int count) {
    return '優先順位 $place/$count';
  }

  @override
  String get extAddonMoveUp => '上へ移動';

  @override
  String get extAddonMoveDown => '下へ移動';

  @override
  String get extAddonCheck => 'このアドオンを確認';

  @override
  String get extAddonHelps => 'ほかのアドオンを補助';

  @override
  String get extAddonHelpsLine =>
      'ほかのアドオンにない詳細情報と検索を提供します。オフにすると、一部の作品を開けなくなります。';

  @override
  String get extAddonRemoveBody =>
      'このアドオンのカタログとソースは使えなくなります。ブックマークした作品は残り、ほかのアドオンにあれば開けます。';

  @override
  String get extAddonRemoveHelps => 'ほかのアドオンへの詳細情報と検索の提供は続きます。';

  @override
  String extAddonReplaced(String name) {
    return '$name を更新し、以前の設定を新しい設定に置き換えました。';
  }

  @override
  String get extAddonServer => 'サーバー';

  @override
  String get extAddonGives => '提供内容';

  @override
  String get extAddonAbout => 'このアドオンについて';

  @override
  String extAddonSearchHint(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'アドオンを検索（$count）',
      zero: 'アドオンを検索',
    );
    return '$_temp0';
  }

  @override
  String extAddonNoMatch(String query) {
    return '「$query」に一致するアドオンはありません';
  }

  @override
  String get extAboutCinemeta => 'Stremio 公式の映画・ドラマ一覧（詳細情報付き）';

  @override
  String get extAboutOpenSubtitles => '多くの言語の字幕';

  @override
  String get extDiscoverTitle => 'アドオンを見つける';

  @override
  String extDiscoverFailed(String reason) {
    return 'アドオンの一覧を読み込めませんでした：$reason';
  }

  @override
  String get extDiscoverEmpty => 'Stremio の一覧は現在空です。';

  @override
  String get extDiscoverOffline => 'オフラインです。接続後にもう一度お試しください。';

  @override
  String get extDiscoverUnread => 'Stremio の一覧を読み取れませんでした。後でもう一度お試しください。';

  @override
  String extHubCheckingAddons(int done, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: 'アドオン $done/$total を確認中…',
      one: '$total 個のアドオンを確認中…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineAddons => 'オフライン · 接続が必要です';

  @override
  String extHubNotCheckedAddons(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 個のアドオンを確認できませんでした',
    );
    return '$_temp0';
  }

  @override
  String get extHubAutomaticAddons => '自動で更新されます';

  @override
  String get extUpdateWebView => 'WebView を更新';

  @override
  String get libraryAllDownloads => 'すべてのダウンロード';

  @override
  String extHomeShows(String name) {
    return 'ホームに $name を表示しています';
  }

  @override
  String get extAddonOnExplore => 'このアドオンのカタログは「探索」にあります';

  @override
  String get extensionPageAsks => 'ウェブページ';

  @override
  String get extListInstalled => 'インストール済み一覧';

  @override
  String get extReposInUse => '使用中';

  @override
  String get extReposMore => 'ほかのリポジトリ';

  @override
  String extSearchRepositories(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'リポジトリを検索（$countString）',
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

    return 'インストール済み $countString/$totalString';
  }

  @override
  String extOnOfTotal(int count, int total) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return '有効 $countString/$totalString';
  }

  @override
  String playerSubtitleKeyRefused(
    String service,
    String settings,
    String accounts,
  ) {
    return '$service の API キーが正しくありません。「$settings › $accounts」で再入力してください。';
  }

  @override
  String playerSubtitleSignInRefused(
    String service,
    String settings,
    String accounts,
  ) {
    return '$service のユーザー名またはパスワードが正しくありません。「$settings › $accounts」で再入力してください。';
  }

  @override
  String get extReposFollowed => 'フォロー中の一覧';

  @override
  String playerQualityLoweredSlow(String quality, String better) {
    return '画質を $quality に下げました。$better で再生するには接続が遅すぎます。';
  }

  @override
  String playerSourceChangedSlow(String source, String before) {
    return 'ソースを $source に切り替えました。$before は読み込みが遅すぎました。';
  }

  @override
  String playerTooSlowOffer(String options, String tab) {
    return 'このソースは読み込みが遅すぎます。ほかの選択肢：$options › $tab';
  }

  @override
  String playOnDevice(String name) {
    return '$name で再生';
  }

  @override
  String playOnSent(String name) {
    return '$name に送信しました';
  }

  @override
  String playOnNotReached(String name) {
    return '$name から応答がありません。そのデバイスで SkyStream を開いてください。両方が同じ Wi-Fi に接続されている必要があります。';
  }

  @override
  String playOnRefused(String name) {
    return '$name でこの作品を開けませんでした。';
  }

  @override
  String get phoneRemote => 'スマートフォンリモコン';

  @override
  String get phoneRemoteLineHere => 'スマートフォンで、このデバイスの SkyStream を操作します';

  @override
  String get phoneRemoteLinePhone => 'テレビやパソコンの SkyStream を操作します';

  @override
  String get remoteAllow => 'スマートフォンからの操作を許可';

  @override
  String get remoteAllowLine => 'ホームネットワークで接続します。インターネットは不要です';

  @override
  String get remoteStepNetwork => 'スマートフォンを同じホームネットワークに接続します。';

  @override
  String remoteStepOpen(String settings, String page) {
    return 'スマートフォンで SkyStream を開き、「$settings › $page」に進みます。';
  }

  @override
  String remoteStepChoose(String name) {
    return 'そこで $name を選び、次のコードを入力します：';
  }

  @override
  String get remoteScan => 'または、スマートフォンのカメラでこの QR コードを読み取ってください。';

  @override
  String get remoteQrCode => 'スマートフォンを接続するための QR コード';

  @override
  String remoteAddressHere(String address) {
    return 'スマートフォンでこのデバイスが見つからない場合は、次のアドレスを入力してください：$address';
  }

  @override
  String get remoteCodeSpent => '間違ったコードが何度も入力されました。';

  @override
  String get remotePhones => 'スマートフォン';

  @override
  String get remotePhoneUnnamed => '名前のないスマートフォン';

  @override
  String get remoteForgetPhone =>
      '再接続するまで、そのスマートフォンからこのデバイスの SkyStream を操作できなくなります。';

  @override
  String get remoteForgetDevice => '再接続するまで、このスマートフォンからそのデバイスを操作できなくなります。';

  @override
  String get remoteNotSeen =>
      'スマートフォンからこのデバイスを自動で検出できません。スマートフォンで、このデバイスのアドレスを入力してください。';

  @override
  String get remoteNotAllowed =>
      'SkyStream に、ネットワーク上のデバイスを探す許可がありません。このデバイスの設定の「ローカルネットワーク」で許可してください。';

  @override
  String get remoteNotOpened => 'スマートフォンリモコンをオンにできませんでした。';

  @override
  String get remoteNoNetwork => 'このデバイスはホームネットワークに接続されていません。';

  @override
  String get remoteWindows =>
      'スマートフォンから接続できない場合は、Windows でこのネットワークを「プライベート」に設定してください。それでも接続できない場合は、管理者がファイアウォールで SkyStream を許可する必要があります。';

  @override
  String get remoteYourDevices => '自分のデバイス';

  @override
  String get remoteNearby => 'このネットワーク上のデバイス';

  @override
  String get remoteLooking => 'テレビとパソコンを検索中…';

  @override
  String remoteHowTo(String settings, String page) {
    return 'テレビまたはパソコンで SkyStream を開き、「$settings › $page」に進んでオンにしてください。両方が同じ Wi-Fi に接続されている必要があります。ホテルなど、デバイス同士の通信を遮断するネットワークでは使えません。';
  }

  @override
  String get remoteTypeAddress => 'アドレスを入力';

  @override
  String get remoteTypeAddressLine => 'テレビやパソコンの、コードの下に表示されています';

  @override
  String get remoteAddress => 'アドレス';

  @override
  String get remoteAddressWrong => 'ホームネットワークのアドレスではありません';

  @override
  String get remoteNobodyThere => 'このアドレスの SkyStream から応答がありません';

  @override
  String remoteCodeHelp(String name) {
    return '$name に表示されている 6 桁の数字を入力してください。';
  }

  @override
  String get remoteConnect => '接続';

  @override
  String remoteInvite(String name) {
    return 'このスマートフォンを $name に接続しますか？';
  }

  @override
  String get remoteInviteBody => '接続すると、このスマートフォンで SkyStream を操作できます。';

  @override
  String remoteInviteKnown(String name) {
    return '$name はすでに接続されています。そのデバイスの画面にある QR コードを今読み取った場合にのみ、もう一度接続してください。';
  }

  @override
  String get remoteWrongCode => 'コードが違います。画面を確認して、もう一度入力してください。';

  @override
  String remoteShowsNone(String name, String settings, String page) {
    return '$name にコードが表示されていません。そのデバイスで「$settings › $page」を開いてください。';
  }

  @override
  String remoteBusy(String name) {
    return '$name は別のスマートフォンに対応中です。少し待ってから、もう一度お試しください。';
  }

  @override
  String remoteForgotten(String name) {
    return '$name にこのスマートフォンが登録されていません。もう一度接続してください。';
  }

  @override
  String remoteVersions(String name) {
    return 'このスマートフォンと $name の SkyStream をアップデートしてください。';
  }

  @override
  String remoteConnecting(String name) {
    return '$name に接続中…';
  }

  @override
  String remotePlayingOn(String name) {
    return '$name で再生中';
  }

  @override
  String remoteTitleLooking(String title) {
    return '$title を検索中…';
  }

  @override
  String remoteTitleMissing(String title) {
    return '拡張機能に $title が見つかりませんでした。';
  }

  @override
  String get remoteButtons => 'ボタン';

  @override
  String get remoteKeyboard => 'キーボード';

  @override
  String remoteTypeOn(String name) {
    return '$name に入力';
  }

  @override
  String get remoteTypeHidden => 'すでに入力されている内容は、ここには表示されません。';

  @override
  String get remoteUp => '上';

  @override
  String get remoteDown => '下';

  @override
  String get profiles => 'プロフィール';

  @override
  String get profilesLine => '一人ひとりに専用の履歴とブックマーク';

  @override
  String get profilesNote => '履歴、ブックマーク、視聴記録サービスのアカウントは、プロフィールごとに分かれています。';

  @override
  String get profilesSwitch => '切り替えるには、「ホーム」の上部にあるアイコンを押してください。';

  @override
  String get profileSwitch => 'プロフィールを切り替え';

  @override
  String get profileWho => '誰が視聴しますか？';

  @override
  String get profileAdd => 'プロフィールを追加';

  @override
  String get profilesEdit => 'プロフィールを編集';

  @override
  String get profileEdit => 'プロフィールを編集';

  @override
  String get profileFirst => 'プロフィール 1';

  @override
  String profileLocked(String name) {
    return '$name、PIN が必要';
  }

  @override
  String get profileName => '名前';

  @override
  String get profileNameNeeded => '名前を入力してください';

  @override
  String profileNameLong(int count) {
    return '$count 文字以内で入力してください';
  }

  @override
  String profilesFull(int count) {
    return 'このデバイスに作成できるプロフィールは $count 個までです';
  }

  @override
  String get profilePin => 'PIN';

  @override
  String get profilePinAsked => 'このプロフィールを開くときに入力します';

  @override
  String get profilePinChange => 'PIN を変更';

  @override
  String profilePinOf(String name) {
    return '$name の PIN';
  }

  @override
  String get profilePinChoose => 'PIN を設定';

  @override
  String get profilePinAgain => 'PIN をもう一度入力';

  @override
  String get profilePinDiffers => 'PIN が一致しません。もう一度設定してください。';

  @override
  String get profilePinNote => '4 桁の数字';

  @override
  String profilePinWrong(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'PIN が違います。残り $count 回',
    );
    return '$_temp0';
  }

  @override
  String profilePinWait(String time) {
    return 'PIN の間違いが多すぎます。$time 後にもう一度お試しください';
  }

  @override
  String profilePinDigits(int count, int all) {
    return '$all 桁中 $count 桁を入力済み';
  }

  @override
  String get profilePinDelete => '最後の 1 桁を削除';

  @override
  String get profilePinForgot => 'PIN をお忘れですか？';

  @override
  String profileForgetTitle(String name) {
    return 'このデバイスからプロフィール「$name」を削除しますか？';
  }

  @override
  String profileEmptyTitle(String name) {
    return 'このデバイスのプロフィール「$name」の内容をクリアしますか？';
  }

  @override
  String get profileForgetBody =>
      '忘れた PIN を表示したり、スキップしたりすることはできません。この操作を行うと、このデバイスにある、このプロフィールの履歴、ブックマーク、視聴済みマーク、視聴記録サービスのログイン情報が削除されます。';

  @override
  String get profileForget => '削除';

  @override
  String get profileEmpty => '内容をクリア';

  @override
  String get profileDelete => 'プロフィールを削除';

  @override
  String profileDeleteTitle(String name) {
    return 'プロフィール「$name」を削除しますか？';
  }

  @override
  String get profilesResetOthers => 'このデバイスにあるほかのプロフィールも、その内容を含めてすべて削除されます。';

  @override
  String get profileDeleteBody =>
      'このプロフィールの履歴、ブックマーク、視聴済みマーク、視聴記録サービスのログイン情報が削除されます。同期している場合は、ほかのデバイスからも削除されます。';

  @override
  String get profileKeptApart => 'プロフィールごとに別々';

  @override
  String get profileOwnHistory => '履歴、ブックマーク、視聴済みマーク';

  @override
  String get profileOwnHistoryNote => 'それぞれのプロフィールが専用のものを持ちます';

  @override
  String get profileOwnTrackers => '視聴記録サービスのアカウント';

  @override
  String get profileShared => '拡張機能、ダウンロード、アプリの設定は、このデバイスを使う全員で共有されます。';

  @override
  String get profilePinIsALock =>
      'PIN は、ほかの人がプロフィールを開けないようにするものです。データを暗号化するものではありません。';

  @override
  String get profileFaceSmile => '笑顔';

  @override
  String get profileFaceLaugh => '大笑い';

  @override
  String get profileFaceShades => 'サングラス';

  @override
  String get profileFaceSurprise => 'びっくり';

  @override
  String get profileFaceSquint => '目をぎゅっと閉じた笑顔';

  @override
  String get profileFaceWink => 'ウインク';

  @override
  String get profileFaceSleep => '寝顔';

  @override
  String get profileFaceTongue => '舌を出した顔';

  @override
  String get backupAndSync => 'バックアップと同期';

  @override
  String get backupAndSyncLine => 'データをファイルに保存、またはファイルから復元します';

  @override
  String get backupAndSyncLineBoth => 'データをすべてのデバイスで同期、またはファイルに保存します';

  @override
  String get backup => 'バックアップ';

  @override
  String get backupSave => 'バックアップを保存';

  @override
  String get backupSaveLine => '履歴、ブックマーク、拡張機能、設定を 1 つのファイルにまとめます';

  @override
  String get backupRestoreFrom => 'ファイルから復元';

  @override
  String get backupRestoreFromLine => '復元する前に中身を確認できます';

  @override
  String get backupUndo => '前回の復元を元に戻す';

  @override
  String get backupUndoLine => 'SkyStream を終了するまで元に戻せます';

  @override
  String get backupProtect => 'パスワードで保護';

  @override
  String get backupOpenNote =>
      'このファイルを手に入れた人は、誰でも中身を読めます。そのため、ログイン情報、API キー、アドオンのアドレス、拡張機能が保存したデータは、ファイルに含まれません。';

  @override
  String get backupSealedNote =>
      'ログイン情報も含めて、すべてがファイルに保存されます。パスワードがなければ誰も開けません。パスワードをリセットする方法はありません。';

  @override
  String get backupPasswordAgain => 'パスワード（確認用）';

  @override
  String backupPasswordShort(int count) {
    return '$count 文字以上';
  }

  @override
  String get backupPasswordDiffers => 'パスワードが一致しません';

  @override
  String get backupNobody => 'プロフィールにチェックを入れてください';

  @override
  String get backupSaveShort => '読み取れなかったログイン情報またはキーがあり、ファイルに含まれていません。';

  @override
  String get backupSaved => 'バックアップを保存しました';

  @override
  String get backupSaveFailed => 'バックアップを保存できませんでした';

  @override
  String backupNoneFound(String folder) {
    return '$folder に、SkyStream から見えるバックアップはありません';
  }

  @override
  String get backupOtherFile => '別のファイルを選択';

  @override
  String get backupNoWindow => 'このデバイスには、ファイルを選択する画面がありません。';

  @override
  String get backupNotOne => 'このファイルは SkyStream のバックアップではありません。';

  @override
  String get backupNewer =>
      'このバックアップは、より新しいバージョンの SkyStream で作成されました。先にアプリをアップデートしてください。';

  @override
  String get backupDamaged => 'このバックアップは破損しているか、不完全です。';

  @override
  String get backupTooLarge => 'サイズがバックアップの上限を超えています。';

  @override
  String get backupOpenHelp => 'このバックアップは保護されています。保存したときのパスワードを入力してください。';

  @override
  String get backupOpen => 'バックアップを開く';

  @override
  String get backupWrongPassword => 'このバックアップのパスワードではありません';

  @override
  String get backupRestore => '復元';

  @override
  String backupFrom(String system, String date) {
    return 'SkyStream のバックアップ（$system、$date）';
  }

  @override
  String backupFromDate(String date) {
    return 'SkyStream のバックアップ（$date）';
  }

  @override
  String get backupTrust => '自分で作成したバックアップか、信頼できるバックアップだけを復元してください。';

  @override
  String get backupHistory => '履歴と視聴済みマーク';

  @override
  String backupTitles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '作品 $count 件',
    );
    return '$_temp0';
  }

  @override
  String backupEpisodes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 話',
    );
    return '$_temp0';
  }

  @override
  String backupRepositories(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'リポジトリ $count 件',
    );
    return '$_temp0';
  }

  @override
  String get backupSettingsHold => 'プレイヤー、字幕、ネットワークなど';

  @override
  String get backupAccountsHold => 'ログイン情報、パスワード、API キー';

  @override
  String get backupAccountsNone => 'パスワード付きのバックアップにのみ含まれます';

  @override
  String get backupNone => 'このバックアップにはありません';

  @override
  String get backupHere => 'このデバイスに今あるデータ';

  @override
  String get backupKeep => '残して追加';

  @override
  String get backupKeepNote => 'このデバイスのデータはすべて残ります。両方にあるものは、新しいほうが優先されます。';

  @override
  String get backupReplace => '置き換え';

  @override
  String get backupNotWhole =>
      'このファイルは一部が欠けているか、読み取れません。そのため、今あるデータへの追加だけが可能で、置き換えは行われません。';

  @override
  String get backupReplaceNote =>
      'チェックを入れた項目は、バックアップとまったく同じ内容になります。その項目のうち、バックアップにないデータはこのデバイスから削除されます。';

  @override
  String get backupReplaceTitle => 'このデバイスのデータを置き換えますか？';

  @override
  String get backupCanUndo => 'SkyStream を終了するまでは元に戻せます。';

  @override
  String get backupRestored => 'バックアップを復元しました';

  @override
  String backupAdded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 件を追加しました',
    );
    return '$_temp0';
  }

  @override
  String backupChanged(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 件を変更しました',
    );
    return '$_temp0';
  }

  @override
  String backupRemoved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 件を削除しました',
    );
    return '$_temp0';
  }

  @override
  String get backupNothingNew => 'すべてのデータがすでにこのデバイスにありました。';

  @override
  String backupUnread(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 件を読み取れませんでした。',
    );
    return '$_temp0';
  }

  @override
  String backupAddonsByHand(String names) {
    return '次のリポジトリとアドオンは、アドレスがファイルに含まれていないため、自分でもう一度追加してください：$names';
  }

  @override
  String get backupStartsAnew => 'ログイン情報を反映するため、SkyStream を再起動します。';

  @override
  String get backupRestoreFailed =>
      '一部のデータを復元できませんでした。もう一度試すか、「バックアップと同期」で元に戻してください。';

  @override
  String get backupUndoTitle => '前回の復元を元に戻しますか？';

  @override
  String get backupUndoBody =>
      'バックアップによって追加または変更されたデータは、復元前の状態に戻ります。復元後に自分で変更した内容は残ります。インストールされた拡張機能も残ります。';

  @override
  String get backupUndoKeepsAccounts =>
      '復元前にログイン情報の一部を読み取れなかったため、ログイン情報は今の状態のまま残ります。';

  @override
  String get backupUndone => '復元を元に戻しました';

  @override
  String get collections => 'コレクション';

  @override
  String get collectionsAllBookmarks => 'すべてのブックマーク';

  @override
  String get collectionNew => '新規コレクション';

  @override
  String get collectionAdd => 'コレクションに追加';

  @override
  String collectionTitles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '作品 $count 件',
      zero: '作品はまだありません',
    );
    return '$_temp0';
  }

  @override
  String get collectionName => '名前';

  @override
  String collectionNameFault(int count) {
    return '$count 文字以内の名前を入力してください。';
  }

  @override
  String get collectionRename => '名前を変更';

  @override
  String get collectionChangeOrder => '順番を変更';

  @override
  String get collectionOrderByRemote =>
      'OK ボタンで作品を選び、矢印ボタンで移動してから、もう一度 OK ボタンを押してください。';

  @override
  String get fieldPressOk => 'OK ボタンを押して入力';

  @override
  String get collectionOrderByHand => '作品をドラッグして、好きな順番に並べてください。';

  @override
  String collectionPlace(int number, int count) {
    return '$number/$count';
  }

  @override
  String collectionDeleteAsk(String name) {
    return 'コレクション「$name」を削除しますか？';
  }

  @override
  String get collectionDeleteKeeps => '中の作品はブックマークに残ります。';

  @override
  String get collectionTakeOut => 'このコレクションから削除';

  @override
  String collectionAdded(String name) {
    return '「$name」に追加しました';
  }

  @override
  String collectionTakenOut(String name) {
    return '「$name」から削除しました';
  }

  @override
  String get collectionEmpty => '作品を追加するには、作品のメニューで「コレクションに追加」を選択してください。';

  @override
  String get sync => '同期';

  @override
  String get syncLine => '履歴、ブックマーク、視聴済みマーク、拡張機能、設定。このデバイスから送信される前に暗号化されます。';

  @override
  String get syncLater => '現在、サーバーに接続できません。アプリが自動的に再試行します。';

  @override
  String get syncWaiting =>
      '接続しました。もう一方のデバイスのデータをここに同期するには、そのデバイスでも SkyStream を開いてください。';

  @override
  String get syncGone =>
      '同期は終了しました。別のデバイスで終了されたか、このデバイスが長い間使われていなかったためです。このデバイスのデータは残ります。続けるには、もう一度オンにするか、コードを入力してください。';

  @override
  String get syncTooOld =>
      '別のデバイスの SkyStream のほうが新しいバージョンです。同期を続けるには、このデバイスでもアップデートしてください。';

  @override
  String get syncStuck =>
      '同期を続けられません。このデバイスのパスワード保管場所がロックされているか、デバイスの空き容量がありません。アプリが自動的に再試行します。';

  @override
  String get syncHeld =>
      '以前 SkyStream が正常に起動しなかったため、同期を一時停止しています。アプリを終了して開き直してから、もう一度お試しください。';

  @override
  String get syncNotKept =>
      'このデバイスに同期用のキーを保存できませんでした。パスワード保管場所がロックされている可能性があります。ロックを解除するか、デバイスを再起動してから、もう一度お試しください。';

  @override
  String get syncKeyUnprotected =>
      'このデバイスの安全な保存領域に、SkyStream の同期用のキーを保存できないため、代わりにアプリの設定ファイルに保存されます。このファイルを読み取れば誰でも、デバイス間で共有している内容を見たり変更したりできます。Mac では、ほかのプログラムにも可能です。';

  @override
  String get syncYourDevices => '自分のデバイス';

  @override
  String syncSynced(String when) {
    return '同期：$when';
  }

  @override
  String get syncThisDevice => 'このデバイス';

  @override
  String get syncPhone => 'スマートフォン';

  @override
  String get syncTablet => 'タブレット';

  @override
  String get syncTv => 'テレビ';

  @override
  String get syncComputer => 'パソコン';

  @override
  String get syncAdd => 'デバイスを追加';

  @override
  String get syncAddLine => '読み取りまたは入力用のコードを表示します';

  @override
  String get syncPicture => 'QR コードと、その横に文字のコード';

  @override
  String get syncScan => 'もう一方のデバイスでこの QR コードを読み取ってください';

  @override
  String syncOrType(String settings, String page, String enter) {
    return 'または、そのデバイスで「$settings › $page › $enter」に進み、次のコードを入力します：';
  }

  @override
  String get syncOnce => '今から 10 分以内に 1 回だけ使えます';

  @override
  String get syncRanOut => 'このコードは期限切れです。';

  @override
  String syncCame(String name) {
    return '$name が接続されました';
  }

  @override
  String get syncEnter => 'コードを入力';

  @override
  String get syncEnterLine => 'データがあるデバイスのコードを使います';

  @override
  String syncEnterHelp(String settings, String page, String add) {
    return 'データがあるデバイスで「$settings › $page › $add」に進み、表示されたコードをここに入力してください。';
  }

  @override
  String get syncConnecting => '接続中…数秒かかることがあります。';

  @override
  String get syncCodeShort => 'コードは英字と数字の 12 文字です';

  @override
  String get syncCodeWrong =>
      'このコードは無効か、すでに使えなくなっています。コードは 10 分以内に 1 回だけ使えます。もう一方のデバイスで新しいコードを表示してください。';

  @override
  String get syncTooMany => 'お使いのネットワークからの試行回数が多すぎます。1 時間待ってから、もう一度お試しください。';

  @override
  String get syncTooManyToday => 'お使いのネットワークからの今日の試行回数が多すぎます。明日もう一度お試しください。';

  @override
  String get syncFull => '現在、サーバーには新しいデバイスを受け入れる空きがありません。別の日にもう一度お試しください。';

  @override
  String get syncUnreachable =>
      'サーバーに接続できません。接続を確認するか、しばらくしてからもう一度お試しください。何も変更されていません。';

  @override
  String get syncAskTitle => 'このコードの接続先のデバイスとデータを共有しますか？';

  @override
  String get syncAskShared =>
      '今後、このデバイスとコードの接続先のデバイスは、履歴、ブックマーク、視聴済みマーク、プロフィール、拡張機能、設定を互いに共有します。';

  @override
  String get syncAskHistories => 'このデバイスの履歴と接続先の履歴は 1 つにまとめられ、あとから分けることはできません。';

  @override
  String syncAskProfile(String name) {
    return 'プロフィール「$name」は、接続先の最初のプロフィールと 1 つになります。両方の履歴は 1 つにまとめられ、あとから分けることはできません。';
  }

  @override
  String get syncAskStays => 'ログイン情報、キー、パスワード、ダウンロードは共有されず、このデバイスに残ります。';

  @override
  String get syncAskOwn =>
      'このコードが、手元にある自分のデバイスに表示されている場合にのみ続けてください。ほかの人から送られてきたコードの場合は、その人に視聴内容を見られ、変更される可能性もあります。さらに、その人の拡張機能がこのデバイスに追加されます。';

  @override
  String get syncConnect => '接続';

  @override
  String get syncJoined => '接続しました。ほかのデバイスのデータは、バックグラウンドで同期されます。';

  @override
  String get syncAlready => 'このデバイスはすでに同期しています';

  @override
  String syncAlreadyLine(String sync) {
    return 'このデバイスをほかのデバイスに接続するには、まずここで「$sync」をオフにしてください。';
  }

  @override
  String get syncOffTitle => '同期をオフにしますか？';

  @override
  String get syncOffLine =>
      'このデバイスのデータはここに残り、ほかのデバイスはこのデバイスなしで同期を続けます。すべてのデバイスで同期を終了することもできます。その場合、サーバーに保存されているデータは削除されます。';

  @override
  String get syncOffHere => 'このデバイスのみ';

  @override
  String get syncOffAll => 'すべてのデバイス';

  @override
  String get syncAddons => '手動で追加が必要';

  @override
  String syncAddonsBody(String page, String names) {
    return 'アドレスに個人用のキーが含まれている場合があるため、同期されません。「$page」で追加してください：$names';
  }

  @override
  String get backupOthersToo => 'このデバイスと同期している自分のほかのデバイスも変更されます。';

  @override
  String backupSyncIsEasier(String sync) {
    return 'データを別のデバイスに移すなら、ファイルのいらない「$sync」のほうが簡単です。';
  }

  @override
  String get settingsResetEndsSync => 'このデバイスの同期は終了します。ほかのデバイスのデータはそのまま残ります。';

  @override
  String get backupUndoConfirm => '復元を元に戻す';

  @override
  String get discordStatus => 'Discord ステータス';

  @override
  String get discordStatusLine => '視聴中の作品を Discord のフレンドに表示します';

  @override
  String get forYou => 'あなたへのおすすめ';

  @override
  String get forYouLine => '視聴履歴とブックマークをもとに選んだ作品をホームに表示します';

  @override
  String get notInterested => '興味なし';

  @override
  String accountPageHelpOpen(String service) {
    return '$service のページを開き、SkyStream を許可してください。';
  }

  @override
  String get accountPageHelpTv =>
      'スマートフォンで QR コードを読み取るか、いずれかのデバイスでこのアドレスを開いてください。次に、開いたページで SkyStream を許可してください。';

  @override
  String accountPageNoBrowser(String address) {
    return 'ブラウザが開きませんでした。いずれかのデバイスで $address を開いてください。';
  }

  @override
  String get accountTmdbKeeps => 'ウォッチリストと評価は TMDB に残ります。';

  @override
  String get tmdbWatchlist => 'TMDB ウォッチリスト';

  @override
  String get tmdbWatchlistAdd => 'TMDB ウォッチリストに追加';

  @override
  String get tmdbWatchlistRemove => 'TMDB ウォッチリストから削除';

  @override
  String get tmdbWatchlistEmpty =>
      '作品を追加するには、作品のメニューで「TMDB ウォッチリストに追加」を選択してください。';

  @override
  String get tmdbRate => 'TMDB で評価';

  @override
  String get tmdbRatingRemove => '評価を削除';

  @override
  String get tmdbRatingRemoved => '評価を削除しました';

  @override
  String tmdbStars(int count) {
    return '星 10 個中 $count 個';
  }

  @override
  String get debridServiceNames => 'Real-Debrid、AllDebrid、TorBox';

  @override
  String get importNewsDone => 'すべて引き継ぎました';

  @override
  String get importNewsNotThisTime => '今回もうまくいきませんでした';

  @override
  String get importNewsStartsAnew => '引き継いだデータを表示するため、SkyStream を再起動します。';

  @override
  String get titleOfflineSaved => 'オフライン · ダウンロードを表示中';

  @override
  String get server => 'サーバー';

  @override
  String get serverLineOurs => '同期とウォッチパーティーは SkyStream のサーバーを使用します';

  @override
  String serverLineOwn(String server) {
    return '同期とウォッチパーティーは $server を使用します';
  }

  @override
  String get serverLineNone => '同期とウォッチパーティー用：自分専用のサーバー';

  @override
  String get serverHelp =>
      'SkyStream は、すべてのデータを暗号化してからこのデバイスの外に送ります。SkyStream のサーバーを使いたくない場合は、自分のサーバーを無料で公開できます。';

  @override
  String get serverGuide => '設定方法';

  @override
  String get serverUse => 'このサーバーを使用';

  @override
  String get serverUseOurs => 'SkyStream のサーバーを使用';

  @override
  String get serverWantsHttps => '自宅のネットワークの外では、アドレスは https:// で始まる必要があります。';

  @override
  String get serverNotReached => 'サーバーが応答しません。アドレスと接続を確認してください。';

  @override
  String get serverOther => 'このアドレスには何かありますが、SkyStream 用のサーバーではありません。';

  @override
  String get serverUnready =>
      'このサーバーは設定が完了していないか、古すぎます。パソコンでセットアップをもう一度実行してください。';

  @override
  String get serverMoveTitle => 'このデバイスの現在の同期から抜けますか？';

  @override
  String get serverMoveBody =>
      'このデバイスは、もう一方のサーバーで新しい同期を開始します。デバイス内のデータは残ります。ほかのデバイスは、このデバイスなしで一緒に同期を続けます。あとで新しい同期に追加してください。';

  @override
  String syncAskServer(String server) {
    return 'ほかのデバイスの同期は、SkyStream のサーバーではなくサーバー $server を使用しています。このデバイスも今後そのサーバーを使用します。ウォッチパーティーでも同じです。';
  }

  @override
  String get syncAskServerOurs =>
      'ほかのデバイスの同期は、SkyStream のサーバーを使用しています。このデバイスも今後ふたたびそのサーバーを使用します。ウォッチパーティーでも同じです。';

  @override
  String syncOtherServer(String server) {
    return 'もう一方のデバイスが別のサーバーを使用している場合は、まずここの「$server」で同じものを選んでください。';
  }

  @override
  String syncAddServer(String row, String server) {
    return 'コードを手で入力する場合は、先にそのデバイスの「$row」でこのサーバーを入力してください：$server';
  }

  @override
  String partyAskTitle(String server) {
    return '$server に接続しますか？';
  }

  @override
  String get partyAskBody =>
      'このウォッチパーティーは SkyStream のサーバーではなく、だれかが自分で運営しているサーバーにあります。運営者には、あなたのインターネットアドレスと参加している時間は見えますが、タイトル、名前、メッセージは見えません。だれから招待されたかわかる場合だけ続けてください。';

  @override
  String partyOn(String server) {
    return 'このウォッチパーティーはサーバー $server にあります。';
  }

  @override
  String get partyInviteLine => 'ほかの人に招待を送るか、画像を読み取ってもらってください。コードだけでは参加できません。';

  @override
  String get partyInviteCopy => '招待をコピー';

  @override
  String partyInvitationLink(String title, String link) {
    return 'SkyStream で「$title」を一緒に見よう。このリンクを開くか、SkyStream の「設定」を開いて「コードで参加」を選び、そこに貼り付けてね：$link';
  }

  @override
  String get partyPasteInvitation => '専用のサーバーにある場合は、招待全体をここに貼り付けてください。';

  @override
  String get partyTryOurs => 'SkyStream のサーバーで探す';

  @override
  String get titleDownloadOnMobileData => 'モバイルデータ通信を使用しています。';
}
