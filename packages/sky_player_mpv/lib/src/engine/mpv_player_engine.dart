import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import '../client/mpv_client.dart';
import '../ffi/ffi_mpv_client.dart';
import '../ffi/library_locator.dart';
import '../ffi/win32_window.dart';
import '../media_keys/mpris.dart';
import '../media_keys/mpv_media_controls.dart';
import '../media_keys/system_controls.dart';
import '../media_keys/system_sleep.dart';
import '../osd_host/osd_fonts.dart';
import '../osd_host/viewer_keyboard.dart';
import '../sky_player_mpv.dart';
import 'engine_cache.dart';
import 'host_info.dart';
import 'line_speed.dart';
import 'mpv_capabilities.dart';
import 'opened_ahead.dart';
import 'mpv_options.dart';
import 'mpv_playback.dart';
import 'mpv_screen.dart';
import 'mpv_subtitles.dart';
import 'picture_place.dart';
import 'port_window.dart';
import 'running_mpv.dart';
import 'subtitle_height.dart';

typedef SystemControlsFactory = SystemControls Function({
  required void Function(RemoteCommand command) onCommand,
  required void Function() onRaise,
});

/// The Windows and Linux engine: mpv, in a window of its own.
///
/// It keeps the port's rules that are the same for every call: nothing after
/// [dispose], and what it can't do is refused before anything happens. The rest
/// is [MpvPlayback]'s.
final class MpvPlayerEngine implements PlayerEngine {
  /// mpv starts right away, so that the first film needn't wait for it.
  MpvPlayerEngine([MpvEngineConfig? config])
    : this._(config ?? SkyPlayerMpv.config);

  /// An engine on a made-up Windows.
  @visibleForTesting
  MpvPlayerEngine.onWindows(
    MpvEngineConfig config, {
    required Win32Window win32,
    required ViewerKeyboard keyboard,
  }) : this._(config, win32: win32, keyboard: keyboard);

  /// An engine with made-up [controls] of the system.
  @visibleForTesting
  MpvPlayerEngine.withControls(
    MpvEngineConfig config, {
    required SystemControlsFactory controls,
  }) : this._(config, controls: controls);

  MpvPlayerEngine._(
    this._config, {
    Win32Window? win32,
    ViewerKeyboard? keyboard,
    SystemControlsFactory? controls,
  }) {
    _screen = switch (MpvScreen.systemOf(_host)) {
      final system? => MpvScreen(
        config: _config,
        system: system,
        stopPlaying: () => playback.unload(),
        failPlaying: () => playback.failWithWindow(),
        placePicture: ({required left, required right}) =>
            _place.setInsets(left: left, right: right),
        win32: win32,
        keyboard: keyboard,
      ),
      null => null,
    };
    final line = LineSpeed.shared;
    _cache = switch (_config.cacheDir) {
      final folder? => EngineCache(folder, line)..open(),
      null => null,
    };
    playback = MpvPlayback(
      start: _startMpv,
      host: _host,
      line: line,
      reports: _reports,
      screen: _screen,
      isUnsure: () => _mpvControls?.isUnsure ?? false,
      onStarted: _onStarted,
      onSubtitle: (codec) {
        _place.hasStyledLines = hasStyles(codec);
        _height.areInOwnPlaces = hasOwnPlaces(codec);
      },
      log: _log,
      onError: _reportError,
    );
    _controls = switch (_host.platform) {
      MpvPlatform.windows => _mpvControls = MpvMediaControls(
        appName: _config.appName,
        fileNow: () => playback.fileNow,
        keep: (properties) => unawaited(playback.keep(properties)),
        goBack: (time) => unawaited(playback.goBack(time)),
        onCommand: playback.tell,
        onExplained: playback.judgeSoon,
      ),
      MpvPlatform.linux => (controls ?? _mpris)(
        onCommand: _reports.send,
        onRaise: () => unawaited(window?.focus()),
      ),
      MpvPlatform.macos => null,
    };
    _reports.snapshots.listen((snapshot) {
      if (snapshot.state == PlaybackState.idle) {
        _controls?.closed();
        _sleep?.end();
      } else {
        _controls?.update(snapshot);
      }
      if (_over.contains(snapshot.state)) unawaited(_cache?.save());
    });
    _height = SubtitleHeight(keep: playback.keep);
    _place = PicturePlace(
      window: _screen?.osd.size,
      keep: playback.keep,
      hasMarginRight: () => !playback.lacksOption(marginRight),
      hasRoom: () => !playback.lacksOption(roomRight),
    );
    _reports.events.listen((event) {
      if (event case VideoSizeChanged(:final width, :final height)) {
        _place.picture = Size(width.toDouble(), height.toDouble());
      }
    });
  }

  final MpvEngineConfig _config;
  late final MpvHostInfo _host = _config.host ?? MpvHostInfo.current();
  final _reports = EngineReports();

  /// Null where the engine has no folder to keep anything in.
  late final EngineCache? _cache;

  /// Null where the engine has no window of its own.
  late final MpvScreen? _screen;
  late EngineCapabilities _capabilities = _capabilitiesWith(
    multiKey: true,
    opensAhead: true,
  );

  @visibleForTesting
  late final MpvPlayback playback;
  late final PicturePlace _place;
  late final SubtitleHeight _height;

  /// Null where there are none: on a Mac.
  late final SystemControls? _controls;

  /// The same on Windows, where they are mpv's.
  MpvMediaControls? _mpvControls;

  late final SystemSleep? _sleep = _host.sleep(
    appName: _config.appName,
    onSleep: _onSleep,
    log: _log,
  );

  static const _over = {
    PlaybackState.idle,
    PlaybackState.ended,
    PlaybackState.failed,
  };

  /// The computer goes to sleep now. What would play on when it wakes is paused
  /// first, and stays so until somebody goes on.
  Future<void> _onSleep() async {
    if (_reports.isClosed) return;
    final PlayerSnapshot(:state, :paused) = current;
    if (paused || _over.contains(state)) return;
    await playback.setPaused(true);
    if (_reports.isClosed) return;
    _reports.send(const RemoteCommand(RemoteAction.pause, handled: true));
  }

  SystemControls _mpris({
    required void Function(RemoteCommand command) onCommand,
    required void Function() onRaise,
  }) => MprisControls(
    appId: _config.appId,
    appName: _config.appName,
    desktopEntry: _config.desktopEntry,
    onCommand: onCommand,
    onRaise: onRaise,
    log: _log,
  );

  Future<MpvClient> _startMpv() async {
    final plan = planLibmpv(_config, _host);
    final options = startupOptions(
      _config,
      _host,
      fontsDir: findOsdFonts(_config, _host),
      platformOptions: plan.platformOptions,
    );
    final client = await switch (_config.clientFactory) {
      final start? => start(options),
      null => FfiMpvClient.start(
        plan,
        options: options,
        logLevel: mpvLogLevel(_config.logLevel),
      ),
    };
    return _mpvControls?.watch(client) ?? client;
  }

  Future<void> _onStarted(RunningMpv mpv) async {
    const version = 'ffmpeg-version';
    final facts = await mpv.readAll(const [version, OpenedAhead.option]);
    final said = facts[version];
    if (said is! String || mpv.isGone) return;
    final capabilities = _capabilitiesWith(
      multiKey: hasMultiKey(said),
      opensAhead: facts[OpenedAhead.option] != null,
    );
    if (capabilities == _capabilities) return;
    _capabilities = capabilities;
    _reports.send(CapabilitiesChanged(capabilities));
  }

  EngineCapabilities _capabilitiesWith({
    required bool multiKey,
    required bool opensAhead,
  }) => mpvCapabilities(
    multiKey: multiKey,
    opensAhead: opensAhead,
    hasScreen: _screen != null,
  );

  /// A call that went wrong has no effect (rule 13), but it is a mistake in here.
  static void _reportError(Object error, StackTrace stack) =>
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: withoutAddresses('$error'),
          stack: stack,
          library: 'sky_player_mpv',
        ),
      );

  static void _log(String line) {
    if (kDebugMode) debugPrint('mpv: ${withoutAddresses(line)}');
  }

  void _checkAlive() {
    if (_reports.isClosed) throw StateError('The player engine is disposed');
  }

  EngineCapabilities get _guards {
    _checkAlive();
    return _capabilities;
  }

  @override
  EngineCapabilities get capabilities => _capabilities;

  @override
  Future<EngineCapabilities> capabilitiesFor(PlaybackSource source) async =>
      _guards;

  @override
  Stream<PlayerSnapshot> get snapshots => _reports.snapshots;

  @override
  PlayerSnapshot get current => _reports.current;

  @override
  Stream<PlayerEvent> get events => _reports.events;

  @override
  List<TrackInfo> get tracks => _reports.tracks;

  @override
  Future<void> configure(EngineOptions options) async {
    _checkAlive();
    await playback.keep(engineOptionSets(options));
  }

  @override
  Future<void> open(
    PlaybackSource source, {
    Duration? start,
    bool autoPlay = true,
    required BufferBudget budget,
    TrackPreferences preferences = const TrackPreferences(),
    MediaMetadata? metadata,
    Duration? liveTargetOffset,
    bool keepPicture = false,
  }) async {
    _checkAlive();
    if (metadata != null) _controls?.metadata = metadata;
    final isOpen = playback.open(
      source,
      start: start,
      autoPlay: autoPlay,
      budget: budget,
      preferences: preferences,
      keepPicture: keepPicture,
    );
    _controls?.opened(current);
    _sleep?.begin();
    await isOpen;
  }

  @override
  Future<void> preload(
    PlaybackSource source, {
    required BufferBudget budget,
  }) async {
    if (_guards.preload) await playback.preload(source, budget: budget);
  }

  /// mpv takes a new link only at an open.
  @override
  Future<bool> goOnFrom(PlaybackSource source) async {
    _checkAlive();
    return false;
  }

  @override
  Future<void> stop() async {
    _checkAlive();
    await playback.stop();
  }

  @override
  Future<void> play() async {
    _checkAlive();
    await playback.setPaused(false);
  }

  @override
  Future<void> pause() async {
    _checkAlive();
    await playback.setPaused(true);
  }

  @override
  Future<void> seekTo(
    Duration position, {
    SeekMode mode = SeekMode.exact,
  }) async {
    _checkAlive();
    await playback.seek(position, isExact: mode == SeekMode.exact);
  }

  @override
  Future<void> seekToLiveEdge() async {
    _guards.checkLiveEdgeSeek();
    await playback.seekToLiveEdge();
  }

  @override
  Future<void> setScrubbing(bool active) async {
    _guards.checkScrubbing(active);
    await playback.setScrubbing(active);
  }

  @override
  Future<Uint8List?> seekPreview(
    Duration position, {
    required int maxWidth,
  }) async {
    _checkAlive();
    return null;
  }

  @override
  Future<void> setRate(double rate) async {
    _guards.checkRate(rate);
    await playback.keep({'speed': rate});
  }

  @override
  Future<void> setVolume(double volume) async {
    _guards.checkVolume(volume);
    await playback.keep({'volume': volume < 0 ? 0.0 : volume * 100});
  }

  @override
  Future<void> frameStep({bool backward = false}) async {
    _guards.checkFrameStep();
    await playback.frameStep(isBack: backward);
  }

  @override
  Future<void> selectTrack(TrackRef track) async {
    _checkAlive();
    await playback.selectTrack(track);
  }

  @override
  Future<void> selectSecondarySubtitle(TrackRef? track) async {
    _guards.checkSecondarySubtitle(track);
    await playback.selectSecondarySubtitle(track);
  }

  @override
  Future<bool> addSubtitle(ExternalSubtitle subtitle) async {
    _guards.checkAddSubtitle();
    return playback.addSubtitle(subtitle);
  }

  @override
  Future<void> setSubtitleStyle(SubtitleStyle style) async {
    _checkAlive();
    await _height.setStyle(style);
  }

  @override
  Future<void> setSubtitleInsets({
    double bottomFraction = 0,
    double leftFraction = 0,
    double rightFraction = 0,
  }) async {
    _checkAlive();
    await (
      _height.setCovered(bottomFraction),
      _place.setSubtitleMargins(left: leftFraction, right: rightFraction),
    ).wait;
  }

  @override
  Future<void> setSubtitleEncoding(String? charset) async {
    _guards.checkSubtitleEncoding();
    await playback.setSubtitleEncoding(charset);
  }

  @override
  Future<void> setDelays({
    Duration audio = Duration.zero,
    Duration subtitles = Duration.zero,
  }) async {
    _guards.checkDelays(audio: audio, subtitles: subtitles);
    await playback.keep(delayOptions(audio: audio, subtitles: subtitles));
  }

  @override
  Future<void> setVideoFit(VideoFit fit) async {
    _guards.checkVideoFit(fit);
    await _place.setFit(fit);
  }

  @override
  Future<void> setVideoTransform({
    double scale = 1,
    double panX = 0,
    double panY = 0,
  }) async {
    _guards.checkVideoTransform(scale: scale, panX: panX, panY: panY);
    await _place.setTransform(scale: scale, panX: panX, panY: panY);
  }

  @override
  Future<PlaybackStats> stats() async {
    _guards.checkStats();
    return playback.stats();
  }

  @override
  Future<bool> enterPictureInPicture() async {
    _guards.checkPictureInPicture();
    return false;
  }

  @override
  Future<void> setAutoPip(bool enabled) async => _guards.checkAutoPip(enabled);

  /// On a computer nothing pauses when another window is in front.
  @override
  Future<void> setBackgroundPlayback(bool enabled) async =>
      _guards.checkBackgroundPlayback(enabled);

  @override
  Future<void> setMediaMetadata(MediaMetadata? metadata) async {
    _checkAlive();
    _controls?.metadata = metadata;
  }

  @override
  EngineOsd? get osd => _screen?.osd;

  @override
  late final EngineWindow? window = switch (_screen) {
    final screen? => PortWindow(screen.window, playback),
    null => null,
  };

  /// The picture is in mpv's window.
  @override
  Widget buildSurface(BuildContext context) => const SizedBox.shrink();

  @override
  Future<void> dispose() async {
    _checkAlive();
    _reports.close();
    _place.dispose();
    _controls?.dispose();
    _sleep?.end();
    await Future.wait([playback.dispose(), ?_cache?.save()]);
  }
}
