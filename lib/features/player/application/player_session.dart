/// What plays, for as long as one player is open.
///
/// The class is here, with its fields. What it does with them is in the parts
/// under `session/`, one for each concern.
library;

import 'dart:async';
import 'dart:io' show HttpStatus;
import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:collection/collection.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:sky_data/sky_data.dart' show PrefKey, PrefKeys;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    hide Direct;

import '../../../common/background/network_is_metered_provider.dart'
    show networkIsMeteredProvider;
import '../../../common/data/data_providers.dart'
    show episodeWatchStoreProvider, historyStoreProvider, preferencesProvider;
import '../../../common/downloads/release_name.dart' show keepsLanguage;
import '../../../common/downloads/title_downloads.dart';
import '../../../common/l10n/app_locale.dart' show appLocaleProvider;
import '../../../common/l10n/app_texts.dart' show textsIn;
import '../../../common/net/net_providers.dart' show dohResolverProvider;
import '../../../common/net/offline_probe.dart' show offlineProbeProvider;
import '../../../common/net/wifi_sign_in.dart' show wifiSignInProvider;
import '../../../common/playback/filler_marks.dart' show passedNow;
import '../../../common/playback/player_line.dart';
import '../../../common/playback/running_film.dart';
import '../../../common/tracking/watch_tracker.dart' show watchTrackerProvider;
import '../../../core/logger/app_logger.dart' show talker;
import '../../../core/models/tmdb_details.dart';
import '../../../core/models/torrent_status.dart' show TorrentEntry;
import '../../../core/providers/device_info_provider.dart';
import '../../../core/providers/device_memory.dart';
import '../../../core/services/download_service.dart';
import '../../../core/storage/episode_watch_repository.dart';
import '../../../core/storage/history_repository.dart';
import '../../../core/utils/stream_quality_sorter.dart'
    show qualityPreferenceHeight;
import '../../settings/settings.dart'
    show PlayerSettings, playerSettingsProvider;
import '../../skip/skip.dart' show SkipSegment, SkipType;
import '../data/engine/player_engine_provider.dart';
import '../data/known_channels.dart' show knownChannelsProvider;
import '../data/known_servers.dart' show knownServersProvider;
import '../data/nobody_there.dart' show nobodyThereProvider;
import '../data/over_ipv4.dart' show answersOverIPv4Provider;
import '../data/player_platform_service.dart' show PipAction, PlayerFormFactor;
import '../data/proxy/proxy_providers.dart' show proxyGatewayProvider;
import '../data/registry/addon_meta.dart' show kAddonItemSource;
import '../data/torrent_service_provider.dart';
import '../domain/buffer_budget_rule.dart';
import '../domain/buffered_ahead.dart';
import '../domain/clear_key.dart';
import '../domain/episode_navigator.dart';
import '../domain/hls_quality.dart'
    show heightUnderCap, nearestLadderHeight, videoLadderOf, videoTrackFor;
import '../domain/hls_video_length.dart' show looksLikeHls;
import '../domain/link_mirrors.dart';
import '../domain/live_window.dart';
import '../domain/load_trend.dart' show LineTrend, LoadTrend;
import '../domain/media_options.dart';
import '../domain/network_buffer.dart';
import '../domain/next_episode_time.dart';
import '../domain/picture_drops.dart';
import '../domain/playback_progress.dart';
import '../domain/playback_recovery.dart';
import '../domain/playback_source_mapping.dart'
    show
        addressOf,
        hasWindowsPaths,
        isShared,
        isSubtitlePlaylist,
        mediaTypeOf,
        savedFileIsGone,
        sharedFileIsThere,
        toPlaybackSource;
import '../domain/playback_value.dart';
import '../domain/qoe_log.dart';
import '../domain/read_watch.dart';
import '../domain/recovery_policy.dart';
import '../domain/side_car_subtitles.dart' show SideCarSource;
import '../domain/skip_segments.dart' show fetchSkipSegments;
import '../domain/slow_load_watch.dart';
import '../domain/slow_source.dart';
import '../domain/source_facts.dart' show sourceFactsOf;
import '../domain/source_check.dart';
import '../domain/stream_resolver.dart';
import '../domain/subtitle_search_target.dart';
import '../domain/torrent_files.dart';
import '../domain/track_language.dart' show languageCodeOf;
import '../domain/written_uri.dart' show parseAsWritten;
import 'audio_delays.dart';
import 'delivery_plan.dart';
import 'engine_choices.dart' show EngineChoices, engineChoicesProvider;
import 'engine_settings.dart';
import 'film_window.dart';
import 'interceptor_hold_provider.dart';
import 'last_volume_provider.dart';
import 'link_refresh_policy.dart';
import 'link_reload_provider.dart';
import 'panel_data.dart';
import 'playback_history.dart';
import 'playback_notifier.dart';
import 'player_capabilities.dart';
import 'player_notice.dart';
import 'player_qoe.dart';
import 'player_system.dart';
import 'player_track_actions.dart';
import 'player_view_state.dart';
import 'playlist_fetch.dart';
import 'plays_next_provider.dart';
import 'proxied_servers.dart' show proxiedServersProvider;
import 'resume_lookup.dart';
import 'second_subtitle.dart';
import 'slow_hosts.dart' show SlowHosts, slowHostsProvider;
import 'source_check_provider.dart';
import 'torrent_question.dart';
import 'torrent_watch.dart';
import 'track_policy.dart';

part 'session/choosing.dart';
part 'session/coming_back.dart';
part 'session/episodes.dart';
part 'session/film.dart';
part 'session/keeping_up.dart';
part 'session/link_refresh.dart';
part 'session/live.dart';
part 'session/lost_sound.dart';
part 'session/next_ahead.dart';
part 'session/nobody.dart';
part 'session/opening.dart';
part 'session/other_place.dart';
part 'session/picks.dart';
part 'session/recovery.dart';
part 'session/reports.dart';
part 'session/running.dart';
part 'session/sign_in.dart';
part 'session/slow_host.dart';
part 'session/slow_source.dart';
part 'session/sound.dart';
part 'session/surroundings.dart';
part 'session/view.dart';
part 'session/watchdogs.dart';

/// What a session plays.
@immutable
final class PlayerSessionArgs {
  const PlayerSessionArgs({
    required this.item,
    required this.videoUrl,
    required this.moreEpisodes,
    this.episode,
    this.preloadedStreams,
    this.isPicked = false,
    this.isSavedCopy = false,
    this.start,
  });

  final MultimediaItem item;

  /// The plugin's resolution token, not a URL. See [resolvePlayback].
  final String videoUrl;

  final Episode? episode;

  /// Sources already aggregated by a source sheet. When present, no plugin
  /// call is made.
  final List<StreamResult>? preloadedStreams;

  /// Whether the viewer has picked the first of them, and nobody took it for
  /// them.
  final bool isPicked;

  /// Whether they are a copy that the app has saved itself
  /// ([PlayerLaunch.isSavedCopy]).
  final bool isSavedCopy;

  /// Whether the series goes on after the last of [item]'s episodes.
  final bool moreEpisodes;

  /// Where the film begins. Null for where the viewer had left it.
  final LaunchStart? start;
}

/// What a session asks of the screen it plays for.
abstract interface class PlayerSessionHost {
  /// The picture the viewer locked the screen over is gone, and the button that
  /// takes the lock off goes with it: so the lock comes off.
  void clearLock();

  /// A brief word over the video.
  void showToast(PlayerNotice notice);

  /// There is nothing to play and nothing to say about it: back to the title.
  void leaveQuietly();

  /// A new picture is up, and the bars come up over it for a moment.
  void showControls();
}

/// What an end-of-media advance did, which is what the ended card answers.
///
/// The outgoing engine delivers a late `ended` while the next episode is
/// loading, so "an advance is in flight" and "nothing follows" must stay
/// distinct or a card is raised over an episode about to play.
enum _Advance {
  /// The next episode is loading, or an advance already in flight owns the
  /// transition. There is nothing to card.
  playing,

  /// Nothing follows: a film, or the last episode located in the list.
  finished,

  /// Nothing to go on with, and the series may well go on: only the episode is
  /// over.
  unknown,

  /// An episode follows, but the viewer declined it during the credits, so it
  /// was not started. The refusal is honoured and the card offers the episode
  /// back rather than the advance taking it anyway.
  declined,
}

/// How often the stall watchdog looks. One second is far finer than any of its
/// thresholds and costs nothing — the check is arithmetic on two counters.
const Duration _kWatchdogTick = Duration(seconds: 1);

/// How long a picture frozen while the engine retries waits before saying
/// "Reconnecting…": it has said that the network is down, so the line comes at
/// once rather than at the stall ladder's 25 s.
const Duration _kHoldSaysAfter = Duration(seconds: 2);

/// How recently the source must have delivered bytes for a frozen picture to
/// count as a refill rather than a stall. See `_bytesArriving`.
const Duration _kArrivalWindow = Duration(seconds: 5);

/// With this much of a film loaded ahead of where it stands, the engine is there,
/// and what comes in no longer says that it is on its way.
const Duration _kIsLoaded = Duration(seconds: 1);

/// How long a film stands, or opens, before the engine is asked whether it comes
/// in. Most waits are over by then, and no source is given up that early.
const Duration _kAsksAfter = Duration(seconds: 10);

/// How soon after a seek a stall must begin to count as that seek's refill.
const Duration _kAfterSeekSlack = Duration(seconds: 2);

/// How long nothing may come for a film that stands before its server is asked
/// whether it is there. An engine leaves a silent connection after 15 s and asks
/// anew by itself: this is what one needs for that, and a little more.
const Duration _kSilence = Duration(seconds: 18);

/// How long the picture has to have stood by then.
const Duration _kSilentStand = Duration(seconds: 10);

/// How long before the app is off the screen an engine's own pause can come. A
/// pause older than that is the viewer's.
const Duration _kEnginesOwnPause = Duration(seconds: 1);

/// How far from the end the up-next card appears. Matches the card's own
/// countdown, so the offer and the advance land at roughly the same moment.
const Duration _kNextEpisodeLeadIn = Duration(seconds: 15);

/// How far before its place an offer still stands: an engine isn't sure of where
/// it is to a few tenths of a second.
const Duration _kOfferSlack = Duration(seconds: 1);

/// One player: its engine and settings, the source that plays and what is done
/// when it doesn't, the episodes, and the viewer's place in what plays.
///
/// The screen makes it, starts it and disposes of it, and nobody else holds the
/// engine. It has no `BuildContext` and shows nothing: [viewState] says what
/// there is to show, and the screen draws that.
class PlayerSession implements PlayingAttempt {
  PlayerSession({
    required PlayerSessionArgs args,
    required ProviderReader read,
    required PlayerSessionHost host,
    required this.system,
  }) : _args = args,
       _read = read,
       _host = host,
       _episode = args.episode,
       _videoUrl = args.videoUrl,
       _preloaded = args.preloadedStreams,
       _ownFiles = args.isSavedCopy
           ? _filesOf(args.preloadedStreams)
           : const {},
       _beginsAt = args.start?.at,
       _playAsked = args.start?.isPaused ?? false ? false : null {
    final settings = _currentSettings();
    initialFit = videoFitFromSetting(settings.defaultResizeMode);
    engine = read(playerEngineBuilderProvider)();
    playback = PlaybackNotifier(engine)
      ..canGoTo = _canGoTo
      ..onRefused = _sayFromStartOnly;
    tracks = TrackPolicy(
      playback: playback,
      attempt: this,
      read: read,
      say: _notify,
      chose: history.chosenTracks,
      onChosen: history.choseTracks,
    );
    // The subtitles' look follows the settings from here, starting now.
    _settings = ValueNotifier<PlayerSettings>(settings);
    _restyleSubtitles(settings);
    if (engine.capabilities.videoFits.contains(initialFit)) {
      unawaited(engine.setVideoFit(initialFit));
    }
    _nameSubtitleEncoding(settings);
    if (_ownsVolume) {
      final last = read(lastVolumeProvider);
      if (last.volume case final volume?) {
        // The last one may have been louder than this one can be, or than the
        // viewer allows by now.
        final most = math.min(
          engine.capabilities.maxVolume,
          settings.maxVolumePercent / 100,
        );
        unawaited(engine.setVolume(math.min(volume, most)));
      }
      playback.onVolumeSet = last.set;
    }
  }

  /// Whether the player's volume is one of its own, as on a computer. On a
  /// handset it is the device's, and a television's is the set's.
  static bool get _ownsVolume => switch (defaultTargetPlatform) {
    TargetPlatform.macOS ||
    TargetPlatform.windows ||
    TargetPlatform.linux => true,
    TargetPlatform.android ||
    TargetPlatform.iOS ||
    TargetPlatform.fuchsia => false,
  };

  final PlayerSessionArgs _args;
  final ProviderReader _read;
  final PlayerSessionHost _host;
  bool _disposed = false;

  /// The device around this player.
  final PlayerSystem system;

  /// What this device offers. The screen says so, and again when it learns
  /// more: the device can still be unknown when a player opens.
  PlayerCapabilities get capabilities => _capabilities;
  PlayerCapabilities _capabilities = PlayerCapabilities.resolve(
    platform: defaultTargetPlatform,
    form: PlayerFormFactor.unknown,
    obeysOrientationRequests: false,
  );

  /// What kind of device it is, which decides how it turns and how far a buffer
  /// may reach. An early frame of an unknown one turns nothing.
  PlayerFormFactor get form => _capabilities.form;

  /// What this player does and when, one line of the log for each.
  final PlayerQoe qoe = PlayerQoe(QoeLog(sink: (line) => talker.info(line)));

  /// The torrent server, while a torrent plays.
  late final TorrentWatch torrent = TorrentWatch(read: _read);

  /// Which video of a torrent is to play, where only the viewer can say.
  final TorrentQuestion question = TorrentQuestion();

  /// Where the viewer is in what plays.
  late final PlaybackHistory history = PlaybackHistory(
    read: _read,
    item: _args.item,
    moreEpisodes: _args.moreEpisodes,
    // Asked for by a number that is only its place in the list, they can be
    // another episode's.
    credits: () => (currentEpisode?.hasNumber ?? true) ? _credits : const [],
  );

  /// Which audio and which subtitle play.
  late final TrackPolicy tracks;

  /// What the viewer does to them. [tracks] hears of each pick before the
  /// engine does.
  late final PlayerTrackActions trackActions = EngineTrackActions(
    playback,
    sideCars: tracks.sideCars,
    onAudioPicked: tracks.audioPicked,
    onSubtitlePicked: tracks.subtitlePicked,
    onSubtitleFilePicked: tracks.subtitleFilePicked,
    onSubtitleFileLost: tracks.subtitleLost,
    onSubtitlesOff: tracks.subtitlesTurnedOff,
    onAddingFile: tracks.addingFile,
    onAudioDelay: _keepAudioDelay,
  );

  /// The subtitle beside the one that is on.
  late final SecondSubtitle secondSubtitle = SecondSubtitle(playback);

  /// The delays that viewers gave the sound of what they watched, once they are
  /// needed.
  AudioDelays? _audioDelays;

  /// The link whose sound has got its delay.
  String? _delayedLink;

  /// What plays: the engine of this platform.
  late final PlayerEngine engine;

  /// What [engine] reports, and how it is played, paused and sought.
  late final PlaybackNotifier playback;

  /// The way to a source that the engine can't fetch by itself.
  late final ProxyGateway gateway = _read(proxyGatewayProvider);

  /// How the viewer wants pictures scaled when a player opens. The resize
  /// button changes only [_fit], and not the setting.
  late final VideoFit initialFit;

  /// How the video is scaled now.
  ///
  /// Deliberately not reactive to the setting: a value that moved under the
  /// controls would overwrite whatever the viewer had just picked. On the
  /// texture platforms this is the value that does the work.
  late VideoFit _fit = initialFit;

  /// Whether a desktop's window is full screen, as the window itself says it.
  bool _isFullscreen = false;

  /// The tallest picture automatic quality may take, since the device has shown
  /// that a taller one is too much for it. Null until then: the engine knows the
  /// decoder and the screen, and chooses alone.
  int? adaptiveMaxHeight;

  /// The cap of the media opened last - see [renditionCapFor]: the viewer's
  /// pick, or the smaller of [adaptiveMaxHeight] and the quality preference.
  /// Null where none of them says anything.
  int? _renditionCap;

  /// The viewer's player settings as they stand, for the panel's Subtitle
  /// style page, which reads no providers.
  ValueListenable<PlayerSettings> get settings => _settings;
  late final ValueNotifier<PlayerSettings> _settings;

  PlayerSettings _currentSettings() =>
      _read(playerSettingsProvider).asData?.value ?? const PlayerSettings();

  /// A player setting changed. The panel's copy follows, and the engine's lines
  /// do too when the change is one they show.
  void onPlayerSettings(PlayerSettings settings) {
    if (_disposed) return;
    final before = _settings.value;
    _settings.value = settings;
    _restyleSubtitles(settings);
    if (settings.subtitleEncoding != before.subtitleEncoding) {
      _nameSubtitleEncoding(settings);
    }
    // Subtitle files are read again in the new one.
    tracks.sideCars.encoding = settings.subtitleEncoding;
  }

  /// Tells the engine the character set of subtitles that don't name theirs,
  /// where it can be told.
  void _nameSubtitleEncoding(PlayerSettings settings) {
    if (!engine.capabilities.subtitleEncoding) return;
    final encoding = settings.subtitleEncoding;
    unawaited(engine.setSubtitleEncoding(encoding.isEmpty ? null : encoding));
  }

  /// Hands the engine the look [settings] give its lines inside the video.
  /// Subtitle files restyle by themselves, drawn from the settings.
  void _restyleSubtitles(PlayerSettings settings) => playback.engineSubtitles
      .dress(settings, overStyled: _wants(PrefKeys.playerStyledSubtitlesMine));

  /// The viewer wants subtitles that bring their own look in theirs, or not any
  /// more.
  void onStyledSubtitles() {
    if (!_disposed) _restyleSubtitles(_settings.value);
  }

  /// Whether a switch of the player's settings is on.
  bool _wants(PrefKey<bool> key) => _read(preferencesProvider).peek(key);

  /// Intro/outro bands for what plays. Usually empty: both sources are opt-in
  /// and off by default.
  List<SkipSegment> get skipSegments => _skipSegments;
  List<SkipSegment> _skipSegments = const <SkipSegment>[];

  /// Where the closing credits begin.
  Iterable<Duration> get _credits => _skipSegments
      .where((segment) => segment.type == SkipType.outro)
      .map((s) => Duration(milliseconds: (s.startTime * 1000).round()));

  /// Looks up intro/outro segments of [episode] in the background, or of the
  /// film when that is null.
  ///
  /// Never awaited by the open path: both sources are network lookups against
  /// crowdsourced databases, and playback must not wait on a convenience.
  Future<void> loadSkipSegments(Episode? episode) async {
    final ask = ++_skipAsk;
    final segments = await fetchSkipSegments(
      read: _read,
      item: _args.item,
      episode: episode,
    );
    if (_disposed || ask != _skipAsk || segments.isEmpty) return;
    _skipSegments = segments;
    _changed();
  }

  /// Counts who asks for bands. An answer to any but the last is for an episode
  /// that has gone.
  int _skipAsk = 0;

  /// Another episode begins, and the bands were the last one's. So are those that
  /// are still on their way.
  void forgetSkipSegments() {
    _skipAsk++;
    _skipSegments = const <SkipSegment>[];
  }

  QoeLog get _log => qoe.log;

  /// Takes the device over and looks for something to play. The screen calls it
  /// once, before its first build and before any of its widgets listens: this
  /// hears of each of the engine's reports first.
  void start() {
    _publishPanelData();
    // Held for startup, then handed to playback - see [_syncPlayingState].
    // Resolving a cold magnet link can take minutes with nothing playing, and
    // a screen that sleeps through it never gets to the video.
    unawaited(system.keepScreenOn(true));
    system.hideSystemUi();
    playback.addListener(_playbackChanged);
    torrent.addListener(_torrentChanged);
    question.addListener(_askedChanged);
    _watchdog = Timer.periodic(_kWatchdogTick, (_) {
      _checkFirstFrame();
      _checkEngineHold();
      _mindSpareLink();
      _checkStall();
      _mindNobody();
      _askForAddressAgain();
    });
    _engineEvents = engine.events.listen(_onEngineEvent);
    qoe.startMemoryTimer();
    // Asked alongside the links rather than at each open: on a cold Android
    // emulator the platform took 1.3 s to answer.
    // One question for both: whether the network is metered, for the buffer
    // rule, and whether there is one at all, for recovery. Metered on any
    // error, the answer that can't spend data the viewer didn't agree to.
    final network = Connectivity().checkConnectivity();
    _metered = network.then(
      (results) => results.contains(ConnectivityResult.mobile),
      onError: (Object _) => true,
    );
    _memory = readDeviceMemory();
    _listenForConnectivity(network);
    _attachPip();
    _openFilmWindow();
    unawaited(_start());
    // The screen's first build comes after this, and is told nothing of it.
    _changed();
  }

  /// The last thing the screen does with the player. Its own widgets have let
  /// go of all they listened to.
  void dispose() {
    // Order matters: dispose() stops the player, and a stopped one is nowhere
    // in the film. Write first, tear down second. After Back it is written
    // already ([PlayerSessionSurroundings.handBack]).
    history.end();
    _disposed = true;
    torrent
      ..removeListener(_torrentChanged)
      ..stop();
    question
      ..removeListener(_askedChanged)
      ..dispose();
    _waitAwake?.cancel();
    _heldPicture?.cancel();
    _pickCooldown?.cancel();
    _abandonPendingResolve();
    _watchdog?.cancel();
    _dropsTimer?.cancel();
    _loadTimer?.cancel();
    _recoveryTimer?.cancel();
    _ownPause?.cancel();
    // After _disposed is set, so no late publisher writes to a dead notifier;
    // an open panel's builder may still unsubscribe, which a disposed
    // notifier allows.
    _panelData.dispose();
    _runNews.dispose();
    _bufferedFraction.dispose();
    tracks.dispose();
    unawaited(_connectivity?.cancel());
    // Unconditional and required: Android keeps delivering over this channel
    // while it tears the PiP window down, and a handler left registered closes
    // over a player that no longer exists.
    system.detachPip();
    handBack();
    _hold?.complete();
    _log.end(
      _stage == PlayerStage.failed
          ? 'failed'
          : _ended != null
          ? 'ended'
          : 'left',
    );
    playback.removeListener(_playbackChanged);
    unawaited(_engineEvents?.cancel());
    qoe.dispose();
    _settings.dispose();
    _viewState.dispose();
    secondSubtitle.dispose();
    _audioDelays?.close();
    playback.dispose();
    final filmLeft = _filmLeft;
    final engineGoes = filmLeft == null
        ? _endEngine()
        : filmLeft.then((_) => _endEngine());
    unawaited(engineGoes.whenComplete(_letGoOfAll));
    torrent.dispose();
    unawaited(system.keepScreenOn(false));
  }

  Future<void> _endEngine() => _engineEnds ??= engine.dispose();
  Future<void>? _engineEnds;

  /// The app ends with the player open, and maybe nobody disposes of it any more.
  /// When this has ended, all that [PlaybackHistory.end] wrote is stored, the place,
  /// the episode's mark and what the trackers are to hear, and the engine gone with
  /// its threads, so that the process can go.
  Future<void> endWithApp() async {
    history.end();
    _disposed = true;
    final engineEnds = _endEngine();
    await Future.wait([
      _read(historyStoreProvider).settled(),
      _read(episodeWatchStoreProvider).settled(),
      _read(watchTrackerProvider).settled(),
      engineEnds,
    ]);
  }

  // What is listened to, by the class's own names: a method of an extension is
  // another object each time it is named, and could never be taken off again.

  void _playbackChanged() => _onPlaybackValue();

  /// The torrent server has answered. Equal file lists compare equal, so an
  /// answer with nothing new in it never reaches the panel.
  void _torrentChanged() {
    if (_disposed) return;
    _publishPanelData();
    _changed();
  }

  /// The viewer is asked for a video, or has answered.
  void _askedChanged() => _changed();

  /// What the screen draws, whole. It tells its listeners when it is another
  /// one, and never for the position.
  ValueListenable<PlayerViewState> get viewState => _viewState;
  late final ValueNotifier<PlayerViewState> _viewState =
      ValueNotifier<PlayerViewState>(_viewNow());

  /// Something the screen draws may be another thing now. After the writes, not
  /// before: what is written later stays unseen until the next call.
  void _changed() {
    if (_disposed) return;
    _viewState.value = _viewNow();
  }

  void _clearLock() {
    if (!_disposed) _host.clearLock();
  }

  void _notify(PlayerNotice notice) {
    if (!_disposed) _host.showToast(notice);
  }

  // What the tracks' rules ask about the attempt.

  @override
  int get generation => _generation;

  @override
  bool get handedToEngine => _handedToEngine;

  @override
  bool get sawFrames => _sawFrames;

  @override
  String? get attemptStreamUrl =>
      _resolved?.streams.elementAtOrNull(_attemptIndex)?.url;

  /// The file out of a torrent that the viewer picked, while it is what plays
  /// or opens.
  TorrentFile? get _pickedFile => torrent.pickedAt(attemptStreamUrl);

  // The links, and the choice among them.

  ResolvedPlayback? _resolved;

  /// The candidate list as soon as resolution knows it, which is well before
  /// it knows which one to open. Held apart from [_resolved] so there is
  /// something to show the viewer during that decision.
  List<StreamResult> _candidates = const <StreamResult>[];

  /// How each probed candidate is doing, in the order the probes were
  /// dispatched — which is also the failover order, so the first entry still
  /// reading `trying` is the source the player is waiting on.
  final Map<int, ProbeOutcome> _probes = <int, ProbeOutcome>{};

  /// Identifies the resolve in flight. Bumped by every [_start] and carried by
  /// the callbacks resolve hands out, so an answer from a superseded resolve is
  /// dropped rather than written.
  ///
  /// Late probes are real: the race reports candidates that answer after it is
  /// over, and [_candidates] and [_probes] are keyed by index into a list an
  /// episode advance may already have replaced.
  int _resolveGeneration = 0;

  /// Completed with a row the viewer picked while the health probe was still
  /// racing; the resolver ends the race on it. Null once resolution is past
  /// the race.
  Completer<int>? _pick;

  /// Completed when this session stops waiting on the resolve in flight - it
  /// ended, or a new resolve replaced it - so the reachability check stops
  /// and nothing it armed outlives the session.
  Completer<void>? _abandonResolve;

  /// What the resolve in flight asks for links under, cancelled with
  /// [_abandonResolve]: whoever was asked stops, and a late answer is dropped.
  CallScope? _linksScope;

  /// The last link that showed a picture: once the viewer has [_movedOn], an
  /// episode's links are put in order by it. It stays until the next picture,
  /// so a Retry still knows it, and it is never a file on this device, which
  /// says nothing about the links they watch.
  StreamResult? _lastShown;

  /// The source that showed the last picture, by the link it has now, and the
  /// episode it was one of, by its address.
  ({String episode, StreamResult link})? _lastPlayed;

  /// The height the quality setting asked for when [_lastShown] was opened, or
  /// null for Any.
  int? _lastShownAsked;

  /// Whether the viewer went on from the episode this player was opened with.
  bool _movedOn = false;

  /// Mirrors the engine would play only in part, by their index: they wait
  /// until every other has failed.
  final Set<int> _deferred = <int>{};

  /// Those that may play in part all the same: the others have failed, or the
  /// viewer picked them.
  final Set<int> _playsInPart = <int>{};

  /// Sources that failed where the film was to go on, and whose server sends a
  /// file only from its start. By their index; they wait until every other has
  /// failed.
  final Set<int> _refusesPlace = <int>{};

  /// Sources that broke where the film was to go on, before anybody had watched,
  /// and that place: a file can lack its last part, and the place was kept right
  /// before that. By their index; they wait until every other has failed.
  final Map<int, Duration> _breaksAtPlace = <int, Duration>{};

  /// Those that were opened at the film's start for it, which happens once, and
  /// the place where they had broken.
  final Map<int, Duration> _beganAnew = <int, Duration>{};

  /// Whether one of these sources has played for a real stretch. From then on
  /// nobody is sent back to the film's start.
  bool _hasWatched = false;

  /// Sources that the engine couldn't open by itself, and why they go through
  /// the app's proxy since. By their index, until their link is another.
  final Map<int, ProxyReason> _secondWays = <int, ProxyReason>{};

  /// The link whose server was asked last whether it answers over IPv4.
  Uri? _askedOverIPv4;

  /// The attempt, by its [_generation], that the engine has given up without an
  /// answer of its server. Null where the last one that failed had one.
  int? _unanswered;

  /// What the engine can do with the source that opens or plays. Of an engine
  /// with more than one player inside, the port tells only what they all can
  /// once the source has failed.
  EngineCapabilities? _deliveredTo;

  /// Those that were opened at their start as the last resort, which happens
  /// once. The place stays kept.
  final Set<int> _fromStart = <int>{};

  /// Those that have begun in mid-film: their servers can do it, whatever the
  /// check finds.
  final Set<int> _tookPlace = <int>{};

  /// Those whose server was asked for the film's middle, before a jump is
  /// refused ([_canGoTo]).
  final Map<int, Future<void>> _middles = <int, Future<void>>{};

  /// The sources asked whether they send parts at all, as nobody knew.
  final Map<int, Future<void>> _partsAsked = <int, Future<void>>{};

  /// Those that sent it. Until the engine fails to begin there even so.
  final Set<int> _sentMiddle = <int>{};

  /// The furthest place of what plays. An engine keeps the last half minute
  /// before it, also while the film is further back.
  Duration _furthest = Duration.zero;

  /// Where in the film the engine was asked to begin with what it has, by its
  /// open or on the way to another device's place, and null where that was the
  /// start. What the check says of a server can come later.
  Duration? _givenStart;

  /// Whether this resolve has yet to open anything. True from [_start] until
  /// it hands its choice to [_openAttempt]: in that window a pick has nothing
  /// to switch away from, so it becomes [_start]'s choice instead of racing it.
  bool _awaitingFirstOpen = true;

  /// A row picked after the race ended but before the first open began, for
  /// [_start] to open in place of the resolver's own choice.
  int? _pickedBeforeOpen;

  /// There while somebody with a remote chooses among the links; it ends with
  /// their pick, or as there is nothing more to choose ([holdStartup]).
  Completer<void>? _choosing;

  /// Whether nothing is tried at all, because the link that was has failed under
  /// somebody who is choosing. Until the next open.
  bool _rests = false;

  /// The plugin this resolve is asking, by its own name, for the startup view
  /// to say who it is waiting on. Null when no plugin is involved: a local
  /// file, a direct link, or sources a sheet already gathered.
  String? _pluginName;

  /// When the plugin was asked for links: a bot check met since is the one
  /// the startup view waits on.
  DateTime? _linksAskedAt;

  /// Sources the route pre-aggregated. They belong to the FIRST episode only,
  /// so advancing must drop them or the next episode plays this one's streams.
  List<StreamResult>? _preloaded;

  /// The files of the saved copy that plays, or did last: the film's and those of
  /// its subtitles, as the app named them. Only these may be on another machine
  /// ([addressOf]).
  Set<String> _ownFiles;

  static Set<String> _filesOf(List<StreamResult>? copy) => {
    for (final StreamResult(:url, :subtitles)
        in copy ?? const <StreamResult>[]) ...[
      url,
      for (final file in subtitles ?? const <SubtitleFile>[]) file.url,
    ],
  };

  /// The next episode's links, asked for while this one still plays.
  LinksAhead? _ahead;

  /// The address of the episode they are of.
  String? _aheadOf;

  /// What they are asked for under, while somebody is being asked.
  CallScope? _aheadScope;

  /// When they were asked for last in this episode, whatever came of it.
  DateTime? _aheadSent;

  /// Whether that ask is the one shortly before the change.
  bool _aheadIsLast = false;

  /// What the engine was told to get ready beside what plays, until its next
  /// open.
  PlaybackSource? _ready;

  /// How often a mirror's link may be asked for again.
  final LinkRefreshPolicy _refreshes = LinkRefreshPolicy();

  /// The same for asks that nothing may come up for ([_LinkAsk.isQuiet]): they
  /// take nothing from those that somebody waits for.
  final LinkRefreshPolicy _quietRefreshes = LinkRefreshPolicy();

  /// When the link of each row was given, until it shows a picture. Of a list
  /// that was handed over nobody knows.
  final Map<int, DateTime> _linksCame = <int, DateTime>{};

  /// The links are being asked for again, or their answer waits.
  _LinkAsk? _linkAsk;

  /// The same, while the engine is still at the old link: [_mindSpareLink].
  _LinkAsk? _spareLink;

  /// How far the film was loaded, and since when, as its server refused the
  /// engine or the viewer jumped after that, and whether it has moved since.
  ({Duration reach, DateTime since, int seeks, bool moved})? _refusedFrom;

  /// Whether the server has refused the link to us, and the engine may not have
  /// met that yet ([PlayerSessionComingBack.viewerIsThere]).
  bool _foundRefused = false;

  /// When it was asked that last.
  DateTime? _lookedAt;

  /// The attempt ([_generation]) whose link was asked for again: once is
  /// enough, until it shows a picture.
  int _askedAgainFor = -1;

  /// The same, for an ask that nothing may come up for: [_LinkAsk.isQuiet].
  int _askedQuietlyFor = -1;

  /// The rows for which a new link was asked for in vain, until they show a
  /// picture or get one after all.
  final Set<int> _notRenewed = <int>{};

  /// Whether recovery's check has found that the server has the link of this
  /// attempt no more.
  bool _foundGone = false;

  /// Whether it has found a certificate there that nobody can trust.
  bool _foundNotSafe = false;

  /// Whether nobody has answered it there.
  bool _foundNobody = false;

  /// Whether what plays waits for the sign-in of the Wi-Fi, and the attempt
  /// ([_checkGeneration]) for which the system was asked that last.
  bool _signInWanted = false;
  int _signInAskedIn = -1;

  /// Whether the failed screen waited for it when the network went.
  bool _signInLost = false;

  /// What says that the internet is there all the same.
  var _reach = _Reach();

  // The attempt: one source, opened once.

  /// Cancellation token for the open chain. Bumped on every attempt, so a
  /// failover that completes late cannot overwrite a newer one.
  int _generation = 0;

  int _attemptIndex = 0;

  /// Whether the current attempt is a torrent, which is allowed far longer to
  /// produce its first frame — it is waiting on pieces, not on a socket.
  bool _attemptIsTorrent = false;

  /// The torrent among the links that was opened last: its row, and the link as
  /// the list had it. The row can have the address of one of its files by now.
  /// With the number of the file that was the title in it.
  ({int row, StreamResult torrent, int? file})? _torrentAt;

  /// The server's number of the video that this attempt plays, if it is the
  /// torrent itself.
  int? _openedFile;

  /// Whether the engine has been handed this attempt's media yet.
  ///
  /// Until it has, every tick describes the outgoing media: the engine keeps
  /// playing what it had through the download lookup, the resolve and the
  /// proxy handshake that come before the new one. Such a tick means playback
  /// is alive and nothing more.
  bool _handedToEngine = false;

  /// What the engine was last asked to open: the source at its own address, how
  /// the engine got it, and where it was to start. Null before its first one.
  ({PlaybackSource source, Handed delivery, Duration startAt})? _lastOpen;

  /// What the engine may be playing, in the order it was worked out: the
  /// source that opened last, those whose open is still on its way, and those
  /// before them that nothing has taken the place of yet. Each holds what the
  /// gateway made for it.
  final List<Handed> _given = <Handed>[];

  /// Lets go of the extension whose interceptor a source in [_given] plays
  /// through.
  final Map<Handed, void Function()> _holds = <Handed, void Function()>{};

  /// Whether this attempt opened behind a part of the film that its server
  /// doesn't have, and nothing has played there yet: the film's place is still
  /// the one before that part, for whatever comes next.
  bool _behindHole = false;

  /// Whether that is about a minute farther on.
  bool _leavesMinuteOut = false;

  /// Decided from the item and URL at open time, because it governs buffering
  /// and what end-of-media means. From its first picture on the engine knows
  /// better ([_hearLive]).
  bool _isLive = false;

  /// Whether [_isLive] is more than what the address looks like.
  bool _liveIsKnown = false;

  /// Whether the title was live another day ([KnownChannels]).
  bool _wasLiveBefore = false;

  /// The same by the address of each title and episode, as it was when that
  /// opened first. What is found out today is one link's, and not the others'.
  final Map<String, bool> _wereLiveBefore = {};

  /// Whether [_isLive] says no more than that: the engine isn't sure yet.
  bool _isLiveAsBefore = false;

  /// What was written down as live in this session, for the next time.
  String? _keptAsLive;

  /// Since when the picture of such a title is up while nobody has said what it
  /// is.
  DateTime? _undecidedSince;

  /// The links that have ended although their engine had called them live.
  final Set<String> _endedLive = {};

  /// Whether this attempt was opened to play.
  bool _opensPlaying = true;

  /// Whether what opens next is to play, where somebody has said so while there
  /// was nothing yet to play or pause.
  bool? _playAsked;

  /// Where the title begins, where somebody has named the place: until its first
  /// picture, whichever source shows that.
  Duration? _beginsAt;

  /// Whether the viewer has come to the episode from the one before, until it has
  /// a place of this viewing: where only its last minutes were left it starts over,
  /// also with Retry.
  bool _comesOn = false;

  /// Where the film was sent while it opened. It goes there with its picture.
  Duration? _goesTo;

  /// Whether what opens once more over several connections had shown nothing yet
  /// ([_opensOverSeveral]).
  bool _wasUnseen = false;

  /// Whether the failed source is parked: the engine was stopped, and what it
  /// showed last stays. Until the next open.
  bool _parked = false;

  /// The quality preference's height when the media now playing was opened,
  /// or null for Any: Auto's cap until the next open reads the preference
  /// again.
  int? _preferenceHeightAtOpen;

  /// Whether the network is metered: asked once as the player opens, then
  /// kept current by connectivity events (spec 1.8), so an open reads a kept
  /// answer instead of asking the platform again.
  late Future<bool> _metered;

  /// The device's network as last heard of, null before the first answer.
  List<ConnectivityResult>? _network;

  /// Whether the device is being asked for an address, since [_network] is a
  /// "none".
  bool _isAddressAsked = false;

  /// Whether there is a network, as last judged; true before the first answer.
  bool _hasNetwork = true;

  /// The device's memory, read at the session's start and again after each
  /// plan, for the next open: a read is a platform call, up to 0.14 s on the
  /// phone emulator, and no open should wait on one (spec 1.2: every open
  /// reads; it uses the reading taken since the last).
  late Future<DeviceMemory> _memory;

  // What the engine's reports have shown of it.

  /// What [engine] tells of once.
  StreamSubscription<PlayerEvent>? _engineEvents;

  /// Whether the current attempt has produced any playback at all.
  ///
  /// Distinct from a sample there is: a livestream reports no duration and a
  /// short clip is below the resumable threshold, so neither produces a sample
  /// despite playing.
  bool _sawFrames = false;

  /// Whether the bars stay up while the source that has played opens again (spec
  /// 2, *The reopen*: "the picture stays"), whether or not its last picture is
  /// still under them.
  ///
  /// Apart from [_sawFrames] on purpose. That one says this attempt has
  /// played, and the first-frame watch and the stall watchdog depend on it:
  /// kept true through a reopen, an open that never starts would never be
  /// given up on. What the screen shows asks [pictureUp].
  bool _keptPicture = false;

  /// Runs while a channel's bars stay up and wait for its next picture; see
  /// [_staysUp].
  Timer? _heldPicture;

  /// Whether what opens is a source that has played and is opened again by
  /// itself: for the viewer it goes on, and nothing comes up over it.
  bool _goesOnUnseen = false;

  /// Whether the last episode's picture has gone and the next one's hasn't come.
  /// A locked screen stays locked over that.
  bool _betweenEpisodes = false;

  /// Edge detectors. The playback value is level-triggered and an error stays
  /// until the next open, so without these one dead source produces an
  /// unbounded failover storm.
  bool _sawError = false;

  bool _sawEnded = false;

  /// Whether the last value [_onPlaybackValue] read had the engine running.
  bool _ranLastValue = false;

  /// Mirrors the engine's playing flag so the PiP window's middle button can be
  /// re-sent only when it actually flips.
  bool _wasPlaying = false;

  /// What the system was told last of the small window ([_goesOnSmall]).
  bool _toldGoesOnSmall = false;

  /// What an engine with a small window of its own was told last of it.
  bool _toldAutoPip = false;

  // What the screen says about it.

  PlayerStage _stage = PlayerStage.resolving;

  /// Shown under the spinner while opening, when there is something worth
  /// saying - a cold magnet link can take a long time to become playable.
  PlayerNotice? _notice;

  /// Why the last source was given up on, shown under the source line while
  /// the next one opens. Its own field rather than a write to [_notice]:
  /// [_run] and the [_openAttempt] it calls run in one synchronous
  /// stretch, so the status line is overwritten before a frame is drawn.
  /// Cleared by the first frame.
  ({StreamResult source, PlayerFailure failure})? _failReason;

  /// Why nothing plays, on the failed stage.
  PlayerFailure? _failure;

  /// Why playback stopped with nothing playing after it, or null while it is
  /// still going. Non-null is what puts its card up.
  ///
  /// Deliberately not a [PlayerStage]: switching on the stage swaps the Scaffold's
  /// child, and that would unmount the native view out from under the engine.
  EndedKind? _ended;

  /// The next episode, once playback is close enough to the end to offer it.
  /// Null whenever the card is not up.
  Episode? _nextEpisodeOffer;

  /// Where the viewer asked for that offer: at the credits. Null: it came by
  /// itself, [_kNextEpisodeLeadIn] before the end.
  Duration? _offerFrom;

  /// The viewer said no. One refusal per episode - re-offering the card three
  /// seconds later is the behaviour "cancel" exists to prevent. Honoured at
  /// end of media too: a declined episode does not start itself when the
  /// credits run out.
  bool _nextEpisodeDeclined = false;

  /// Whether the start-over affordance is up, and whether this session has
  /// already had its turn. Shown once, on the first frame after a resume point
  /// was applied - not again after every failover.
  bool _showResumeHint = false;

  bool _resumeHintOffered = false;

  /// Where another device left the title, which wasn't known as the first source
  /// was chosen. The film still begins there if that is told before its first
  /// picture. Later it is offered. Null once it is of no use any more.
  ResumeLookup? _late;

  /// The place it has told, while the viewer is offered to go on from there.
  ResumePoint? _otherPlace;

  /// The open that was asked whether its source can be sent there, and whether
  /// it can.
  int? _placeAsked;
  bool _placeGoes = false;

  // Recovery.

  /// What recovery does next (spec 2, *What happens next*): the checks, the
  /// back-off, the waits, the budgets, the walk and the session cap. Told
  /// every resolve's candidates, every open, picture and move, and every
  /// failure with its sign.
  late final RecoveryPolicy _policy = RecoveryPolicy(
    resuming: () =>
        _reopenTarget() > Duration.zero ||
        history.share != null ||
        _toldInTime?.point != null,
    hasLastResort: () => _refusesPlace.isNotEmpty || _deferred.isNotEmpty,
  );

  /// The one timer recovery asks for, at its next due time.
  Timer? _recoveryTimer;

  /// Asks how many pictures the engine has dropped; see [_watchDrops].
  Timer? _dropsTimer;

  /// Looks how fast the source that plays loads; see [_watchLoad].
  Timer? _loadTimer;

  /// Asked for while what plays runs low, so that the downloads rest.
  late final PlayerLine _line = _read(playerLineProvider);

  /// Whether the server of the source that is open was known to slow each
  /// connection by then, so that the proxy reads it over several.
  bool _overSeveral = false;

  /// Leaves what is measured of the server of the source that is open. Null
  /// where nothing was asked of it since it was opened.
  void Function()? _leaveTrial;

  /// Whether the source that plays comes too slowly, and what is done then; see
  /// [_SlowSource].
  final SlowSourceWatch _slowWatch = SlowSourceWatch();
  final SlowSourcePolicy _slowPolicy = SlowSourcePolicy();

  /// The last change to another source because of that, until another one opens.
  _SlowChange? _slowChange;

  /// What the engine told last of the line and of the film, in bits a second.
  ({int line, int film})? _lineFigures;

  /// The quality of the open stream that the waits so far were at.
  int? _slowRung;
  DateTime? _figuresAskedAt;

  /// Whether the film comes in, and when it last did while nothing of it was
  /// loaded where it stands, on [_attemptAge]'s clock: the engine reads its way
  /// to that place.
  final ReadWatch _reads = ReadWatch();
  Duration? _cameInAt;

  /// The rows the viewer has picked in this film. What the quality setting has
  /// chosen is nobody's pick.
  final Set<int> _pickedRows = <int>{};

  /// Whether a server is asked before the film goes on there, and those that were
  /// there and busy; see [_askBefore].
  bool _asksBefore = false;
  final Set<int> _busyRows = <int>{};

  /// Whether the sound of what is open can't be had, the rows of which that is
  /// known, the one the film went on in because of it, and how often it has gone
  /// on in another; see [_LostSound].
  bool _lacksSound = false;
  final Set<int> _soundless = <int>{};
  int? _wentForSound;
  int _soundChanges = 0;

  /// The rows the viewer has been told of that the device can't keep up with.
  final Set<int> _toldTooHeavy = <int>{};

  /// Lets the display sleep at the end of a long wait; see
  /// [_keepAwakeThroughWait].
  Timer? _waitAwake;

  /// Moves on with every open and resolve, so a check's answer for one that
  /// has gone is dropped.
  int _checkGeneration = 0;

  /// The playback's pause requests when the last failure came in: a pause
  /// since then is the viewer's, and the reopen opens paused (decision 15).
  int _pauseRequestsAtFailure = 0;

  /// Whether it was paused when the last failure came in: an engine that goes
  /// on loading can fail while it is.
  bool _pausedAtFailure = false;

  /// What the last failure was, for the start-up view's line when the
  /// reopen after it can't keep the picture.
  PlayerFailure? _lastFailureDetail;

  StreamSubscription<List<ConnectivityResult>>? _connectivity;

  // The watchdogs.

  Timer? _watchdog;

  /// When the current attempt's clocks started, and how long the position
  /// has stood still: the watchdog's whole input, on the wall clock (spec 2:
  /// "It counts wall-clock time, not ticks"). A minute the device slept
  /// counts as a minute, so a connection that died while a laptop slept is
  /// caught as it wakes; a clock correction while playback moves counts as
  /// nothing ([StallClock]).
  DateTime _attemptStartedAt = clock.now();

  final StallClock _stallClock = StallClock();

  /// Set when the stall count starts again, until the next tick: that one
  /// counts as one where the position moved.
  bool _stallRestarted = false;

  /// The highest watchdog rung already fired for the current stall, so each
  /// fires once. Cleared the moment the position moves.
  StallAction _lastStallAction = StallAction.none;

  /// The current attempt's first-frame watch, from the open until its first
  /// picture (plan note 6), and the attempt it watches.
  FirstFrameWatch? _firstFrame;

  int _firstFrameGeneration = -1;

  /// Seeks the watchdog has already forgiven, so a new one can be spotted.
  int _seenSeekRequests = 0;

  /// Where this attempt is on its way to the place that another device told
  /// ([_goesToShare]).
  _ShareWay _shareWay = _ShareWay.none;

  /// The seeks asked for up to this attempt's open, and the app's own since:
  /// one more is the viewer's, by whatever way.
  int _appSeeks = 0;
  bool get _viewerSought => playback.seekRequests != _appSeeks;

  /// How many of them recovery has heard of ([_tellOfJump]).
  int _jumpsTold = 0;

  /// When the viewer last seeked, on [_attemptAge]'s clock: a stall that
  /// begins with one has a refill ahead of it.
  Duration? _lastSeekAt;

  /// Whether the picture stood since a seek when the viewer paused, or when
  /// recovery began.
  bool _restsOnItsWay = false;

  /// When the buffer was last seen to grow, or the film to come in without that,
  /// on [_attemptAge]'s clock. What tells a frozen picture over a source that is
  /// still refilling from one over a source gone quiet - see [_bytesArriving].
  Duration? _bytesArrivedAt;

  /// What the server of what plays gave out in the film's place, for the attempt
  /// whose engine had given up ([_isLeftToWifi]): it isn't asked twice.
  ({int attempt, CheckResult result})? _pageLook;

  /// Where the film stood when its silent server was last asked about it
  /// ([_lookAtSilence]).
  Duration? _silentAt;
  bool _asksSilent = false;

  /// When it is looked at whether anybody is at the server of the source that
  /// opens, for the attempt that has got no answer there, and whether it is the
  /// second time. And whether that is under way ([_mindNobody]).
  ({int attempt, DateTime at, bool again})? _nobodySince;
  bool _asksNobody = false;

  /// How far the buffer reached at the last report.
  Duration _bufferedTo = Duration.zero;

  // The qualities of what plays.

  /// The quality the viewer picked in the Quality tab, as the cap it asks
  /// for, or null for Auto. Holds for the rest of this player session:
  /// failovers and the next episodes open under it too.
  int? _qualityPick;

  /// What automatic quality is held to in this open, because the device can't
  /// keep up with more. Null again with the next one, which is opened with it
  /// as its cap ([adaptiveMaxHeight]).
  int? _heldTo;

  /// The device couldn't decode what automatic quality chose, so the same source
  /// opened once more with [kLighterHeight] at most. Until that has a picture
  /// nobody knows whether the height was to blame: [before] is the limit that
  /// comes back if it wasn't, and [cap] what the open that failed was held to.
  /// [of] is the source's address, and [was] the quality that was on the screen.
  ({String of, int? before, int? cap, int? was})? _lighterTrial;

  /// The step down that the engine was asked for, until its picture is up: how
  /// tall the one is that was too heavy, and for how many more windows of the
  /// count nobody asks what is wrong.
  ({int from, int windows})? _lowering;

  /// The heights the HLS or DASH stream playing offers, tallest first, for
  /// the Quality tab; empty for anything else. See [_onVideoTracks].
  List<int> _qualityLadder = const <int>[];

  /// The source (its URL, before any proxy) [_qualityLadder] is of; null when
  /// there is none.
  String? _qualityLadderOf;

  /// What the system's media controls show, and what the engine was told of it.
  MediaMetadata? _metadata;
  MediaMetadata? _metadataTold;

  /// The video track this open was asked for, on an engine that lets the app
  /// choose. An engine begins by choosing itself.
  TrackRef _videoAsked = const TrackRef.auto(TrackType.video);

  // The episode.

  /// The episode currently playing. Mutable because advancing swaps media in
  /// this same session rather than starting another.
  Episode? _episode;

  /// The plugin token for [_episode]. Starts as the route's, then follows.
  String _videoUrl;

  /// One advance at a time. The engine's ended event, a retry and any future
  /// button can all land within the same second.
  ///
  /// Counted: an episode that is on its way can turn into another one, when the
  /// viewer is asked for the torrent's file and names that one's.
  bool get _advancing => _advances > 0;
  int _advances = 0;

  // What the panel and the bar show.

  /// What the side panel shows, published by [_publishPanelData] from every
  /// place one of its inputs changes, so a failover, a late probe or a torrent
  /// poll reaches an open panel in place. The session's own rather than a provider
  /// because none of its inputs lives in one.
  final ValueNotifier<PanelData> _panelData = ValueNotifier<PanelData>(
    PanelData.empty,
  );

  /// The media the published source list describes.
  ///
  /// The keep-previous rule in [_publishPanelData] needs to tell a re-resolve
  /// of this episode from an advance to the next one.
  Object? _publishedSourcesMedia;

  /// Rows that were opened this resolve and would not play, or stopped. Keyed
  /// the way [_candidates] is indexed, and cleared with it.
  final Set<int> _failedRows = <int>{};

  /// Why each of them would not, the one that failed last at the end.
  final Map<int, PlayerFailure> _rowFailures = <int, PlayerFailure>{};

  /// Rows that have shown a picture this resolve. A picture is proof of reach
  /// no probe can beat, so the source lists call these reachable whatever the
  /// probe said - or, for a torrent or a local file, could not say.
  final Set<int> _playedRows = <int>{};

  /// Guards a row picked on the startup view against remote key-repeat; see
  /// [pickFromStartup]. Held as a Timer so teardown can cancel it - a bare
  /// delayed future outlives the session.
  Timer? _pickCooldown;

  /// How far ahead of the playhead the stream has been fetched, as a fraction
  /// of the media, for the seek bar's buffered band.
  ///
  /// A notifier rather than state: this moves on every stats sample and the
  /// bar is the only thing that cares, so rebuilding the chrome for it would
  /// undo the work that stopped a position tick repainting everything.
  final ValueNotifier<double> _bufferedFraction = ValueNotifier<double>(0);

  // Who holds the film.

  /// Who is asked before what a viewer does takes effect.
  FilmHolder? _holder;

  /// Whether they had it stand last to wait for one of them.
  bool _isWait = false;

  /// Where the film ran when it was last heard of, and where it was before its
  /// last jump. Only while somebody holds it.
  ({Duration place, DateTime at, bool moves})? _ran;
  Duration? _jumpedFrom;

  // The device around the player.

  /// Whether the app is on screen. A backgrounded player freezes its position
  /// legitimately, and recovering from that would reopen sources nobody is
  /// watching.
  bool _foreground = true;

  /// Whether somebody watches, or listens while the app is away: a film in the
  /// engine's small window, or heard behind other apps or in a minimised
  /// window, has to go on by itself. For nobody else does recovery check, ask
  /// or open anything.
  bool get _attended {
    // The engine has put the film down, for nobody was there. It says itself
    // when somebody is, a moment after the app is back on the screen.
    if (engine.current.isDormant) return false;
    if (_foreground) return true;
    if (!playsUnseen) return false;
    // What failed, or is on its way out, can't say what the viewer wants.
    if (_policy.phase != RecoveryPhase.watching || _linkAsk != null) {
      return _playsAfterFailure;
    }
    return _handedToEngine ? !playback.value.paused : _opensPlaying;
  }

  /// Whether the app has gone away - `hidden` or `paused` - and isn't back yet.
  bool _away = false;

  /// Whether the app may be about to go: it is `inactive`, and was there before.
  bool _isLeaving = false;

  /// Whether it played as the app began to leave the screen. An engine pauses
  /// by itself then, except on a computer, and says no more than
  /// that it is paused: this tells that pause from the viewer's
  /// ([_notePauseAtFailure]).
  bool _playedAsLeft = false;

  /// Whether the engine was told to play on while the phone shows another app:
  /// the viewer's setting, as it stood at the last open. The engine doesn't
  /// pause as the app leaves then, so a pause after that is the viewer's, from
  /// the notification.
  bool _playsBehindApps = false;

  /// Since when it is paused, by whomever. Null while it isn't.
  DateTime? _pausedAt;

  /// Whether the engine had put the film down at its last report.
  bool _wasDormant = false;

  /// Tells when something that others read of the film may have changed although
  /// neither the engine nor the view has said so ([PlayerSessionRunning]).
  Listenable get runNews => _runNews;
  final _RunNews _runNews = _RunNews();

  /// Runs from a pause while the app may be about to go until it can't be the
  /// engine's own any more.
  Timer? _ownPause;

  /// Picture-in-picture, as Android's activity or the engine reports it.
  ///
  /// Drives the chrome as well as the watchdog: at PiP size the bars are an
  /// unreadable smear over most of the frame, so the window renders the video
  /// and nothing else.
  bool _inPip = false;

  /// Whether it was the engine: its window stands beside the app. Who said it
  /// tells the two apart, and not what the engine can: that can change with the
  /// source while the window is up.
  bool _pipBeside = false;

  /// Whether [handBack] has run: Back runs it as the route starts to leave,
  /// and [dispose] would otherwise ask again.
  bool _handedBack = false;

  /// Whether the viewer has closed the film's window, and the app is ending.
  bool _closesApp = false;

  /// Whether no picture has said yet how it is shaped, since the player opened.
  bool _awaitsShape = true;

  /// The window of its own that the engine shows the film in, until the viewer
  /// leaves. Null with an engine that has none, and where nobody minds it: then
  /// the rest of these stay as they are.
  FilmWindow? _film;
  ValueNotifier<FilmWindow?>? _openFilm;
  StreamSubscription<EngineWindowEvent>? _filmEvents;

  /// Whether something of the app's stands over the player, and how many
  /// dialogs of the system's are open for it.
  bool _covered = false;
  int _asking = 0;

  /// There while the film waits for either; it ends as they have gone.
  Completer<void>? _hold;

  /// The attempt that was stopped for it, if there was one: it opens again.
  int? _heldAttempt;

  /// There once the viewer has left: it ends when the film's window has gone.
  Future<void>? _filmLeft;
}

/// See [PlayerSession.runNews].
final class _RunNews extends ChangeNotifier {
  void tell() => notifyListeners();
}
