import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../buffer_budget.dart';
import '../capabilities.dart';
import '../engine_reports.dart';
import '../events.dart';
import '../guards.dart';
import '../latest_ask.dart';
import '../options.dart';
import '../osd.dart';
import '../playback_source.dart';
import '../player_engine.dart';
import '../snapshot.dart';
import '../stats.dart';
import '../subtitles.dart';
import '../tracks.dart';
import '../window.dart';

/// An engine that plays nothing. It records each call in [calls] and follows the
/// port's rules, but nothing gets ready, fails or ends until a test says so.
///
/// What a call changes shows as late as rule 14 allows: let the event queue run
/// before reading [current].
final class FakePlayerEngine implements PlayerEngine {
  FakePlayerEngine({EngineCapabilities capabilities = everything})
    : _capabilities = capabilities,
      _osd = capabilities.controlsDrawnByEngine ? FakeEngineOsd() : null {
    _window = capabilities.ownsWindow ? FakeEngineWindow._of(this) : null;
    if (_window != null) _osd?.resize(Size.zero);
  }

  /// Every flag on, but the two of an engine that owns its window.
  static const everything = EngineCapabilities(
    name: 'fake',
    hls: true,
    dash: true,
    dashLive: true,
    dashMultiPeriod: true,
    clearKey: true,
    clearKeyMultiKey: true,
    widevine: true,
    headers: HeaderSupport.all,
    videoInterceptor: true,
    dnsOverHttps: true,
    serverCookies: true,
    authorizationStays: true,
    byteBudget: true,
    backBuffer: true,
    diskCache: true,
    adaptiveBitrate: true,
    videoSelection: VideoSelection.pin,
    preload: true,
    keepsPicture: true,
    seekPreviews: true,
    scrubbing: true,
    frameStep: true,
    liveEdgeSeek: true,
    dvrWindow: true,
    minRate: 0.25,
    maxRate: 4,
    maxVolume: 2,
    audioDelay: true,
    audioPassthrough: true,
    audioCompressor: true,
    decoderModes: {
      DecoderMode.auto,
      DecoderMode.hwPlusSw,
      DecoderMode.swPlusHw,
      DecoderMode.hwOnly,
      DecoderMode.hwPreferSwAudio,
      DecoderMode.hwPreferHwAudio,
    },
    tunneling: true,
    frameRateMatching: true,
    toneMapping: true,
    deinterlace: true,
    hdrOutput: true,
    videoFits: {
      VideoFit.fit,
      VideoFit.crop,
      VideoFit.stretch,
      VideoFit.original,
    },
    videoTransform: true,
    rendersTextSubtitles: true,
    externalSubtitles: true,
    externalSubtitlesWithoutReload: true,
    subtitleStyleFields: {
      SubtitleStyleField.fontFamily,
      SubtitleStyleField.fontScale,
      SubtitleStyleField.bold,
      SubtitleStyleField.italic,
      SubtitleStyleField.textColor,
      SubtitleStyleField.edge,
      SubtitleStyleField.edgeColor,
      SubtitleStyleField.edgeSize,
      SubtitleStyleField.background,
      SubtitleStyleField.backgroundRadius,
      SubtitleStyleField.window,
      SubtitleStyleField.alignment,
      SubtitleStyleField.bottomOffset,
    },
    assStyleOverride: true,
    subtitleDelay: true,
    embeddedSubtitleDelay: true,
    subtitleEncoding: true,
    secondarySubtitles: true,
    pip: true,
    backgroundAudio: true,
    mediaSession: true,
    stats: true,
  );

  static const surfaceKey = Key('fake-player-surface');

  /// One entry per call, in order. `test/fake_player_engine_test.dart` pins the
  /// format of each.
  final List<String> calls = [];

  /// What [capabilitiesFor] answers for a source in here. For any other source
  /// it answers [capabilities].
  final Map<PlaybackSource, EngineCapabilities> routes = {};

  /// The picture [seekPreview] answers for a position. A test that wants the
  /// call to wait returns a future.
  FutureOr<Uint8List?> Function(Duration position)? pictureAt;

  /// What [addSubtitle] answers. True also adds the track, unless its address is
  /// there already.
  bool canReadSubtitles = true;

  /// What [addSubtitle] waits for before it answers. A pick that comes meanwhile
  /// stands, and nothing comes of it once another source is open.
  Future<void> Function()? onAddSubtitle;
  int _textPicks = 0;

  /// What [goOnFrom] answers for the film that is open, after [onGoOnFrom].
  bool canGoOn = false;
  Future<void> Function()? onGoOnFrom;
  int _goOns = 0;

  /// What [stats] answers, after [onStats], and how often it was asked.
  PlaybackStats statsNow = const PlaybackStats(route: 'fake');
  Future<void> Function()? onStats;
  int statsAsked = 0;

  /// What [configure] waits for before it answers.
  Future<void> Function()? onConfigure;

  /// What [open] waits for before it answers. The new source is [current] by
  /// then, so a test can make it fail while the app still waits.
  Future<void> Function()? onOpen;

  /// What [preload] waits for before it answers.
  Future<void> Function()? onPreload;

  /// What [preload] was given last.
  ({PlaybackSource source, BufferBudget budget})? lastPreload;

  PlaybackSource? lastSource;
  Duration? lastLiveTargetOffset;
  bool lastKeepPicture = false;
  BufferBudget? lastBudget;
  TrackPreferences? lastPreferences;
  MediaMetadata? lastMetadata;
  EngineOptions? lastOptions;
  SubtitleStyle? lastStyle;

  EngineCapabilities _capabilities;
  final FakeEngineOsd? _osd;
  late final FakeEngineWindow? _window;
  final _reports = EngineReports();
  final _preview = LatestAsk<Uint8List>();

  /// What was asked for last while it was put down.
  var _playsLater = true;

  bool get isDisposed => _reports.isClosed;

  // What a test makes the engine do.

  /// Makes [snapshot] the [current] one and sends it. When it is the first to say
  /// `ready`, the window comes up before it, or the source fails.
  void emit(PlayerSnapshot snapshot) {
    final getsReady =
        snapshot.state == PlaybackState.ready &&
        current.state != PlaybackState.ready;
    if (getsReady && _window?._comeUp() == false) {
      fail(FailureKind.unknown);
    } else {
      _reports.show(snapshot);
    }
  }

  void send(PlayerEvent event) => _reports.send(event);

  /// The picture is up: what is open plays from where it is, unless paused, and
  /// can be sought in. Without a [duration] it keeps the one it has.
  void becomeReady({Duration? duration}) => emit(
    current.copyWith(
      state: PlaybackState.ready,
      clock: current.clock.stopped().copyWith(playing: !current.paused),
      duration: duration,
      isSeekable: true,
    ),
  );

  /// Sends a `Failed`, after a `failed` snapshot when the engine gives up: like
  /// the real ones it can go nowhere in it then.
  void fail(FailureKind kind, {bool recoverable = false, int? httpStatus}) {
    if (!recoverable) _rest(PlaybackState.failed, isSeekable: false);
    send(
      Failed(
        kind: kind,
        message: httpStatus == null ? kind.name : 'HTTP $httpStatus',
        recoverable: recoverable,
        httpStatus: httpStatus,
      ),
    );
  }

  /// Plays to the end: an `ended` snapshot, and with it [Ended].
  void end() => _rest(PlaybackState.ended);

  void _rest(PlaybackState state, {bool? isSeekable}) => emit(
    current.copyWith(
      state: state,
      clock: current.clock.stopped(),
      isSeekable: isSeekable,
    ),
  );

  /// Puts down what is open, as an engine may while nobody is there (rule 15).
  /// What is asked for until [takeUp] counts from then on.
  void putDown() {
    _playsLater = !current.paused;
    emit(
      current.copyWith(
        state: current.state == PlaybackState.ready
            ? PlaybackState.buffering
            : null,
        paused: true,
        clock: current.clock.stopped(),
        isDormant: true,
      ),
    );
  }

  /// Somebody is back. It loads again: [becomeReady] brings the picture.
  void takeUp() =>
      emit(current.copyWith(paused: !_playsLater, isDormant: false));

  void setTracks(List<TrackInfo> tracks) =>
      send(TracksChanged(List.unmodifiable(tracks)));

  void changeCapabilities(EngineCapabilities capabilities) {
    _capabilities = capabilities;
    send(CapabilitiesChanged(capabilities));
  }

  /// Makes [change] a moment after the call's future has ended. Without
  /// [outlivesOpen] it is dropped when another source was opened by then.
  void _later(void Function() change, {bool outlivesOpen = false}) {
    final openId = _reports.openId;
    void unlessReplaced() {
      if (outlivesOpen || openId == _reports.openId) change();
    }

    scheduleMicrotask(() => scheduleMicrotask(unlessReplaced));
  }

  /// Holds the checks of rule 7. A disposed engine refuses everything first.
  EngineCapabilities get _guards {
    _checkAlive();
    return _capabilities;
  }

  // The port.

  @override
  EngineCapabilities get capabilities => _capabilities;

  @override
  Future<EngineCapabilities> capabilitiesFor(PlaybackSource source) async {
    _checkAlive();
    return routes[source] ?? _capabilities;
  }

  @override
  Stream<PlayerSnapshot> get snapshots => _reports.snapshots;

  @override
  PlayerSnapshot get current => _reports.current;

  @override
  Stream<PlayerEvent> get events => _reports.events;

  @override
  List<TrackInfo> get tracks => _reports.tracks;

  @override
  FakeEngineOsd? get osd => _osd;

  @override
  FakeEngineWindow? get window => _window;

  @override
  Future<void> configure(EngineOptions options) async {
    _record('configure:${options.decoderMode.name}');
    lastOptions = options;
    if (onConfigure case final hook?) await hook();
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
    final at = start?.inMilliseconds ?? 'default';
    _record('open:${_uriOf(source)}@$at${autoPlay ? '' : ':paused'}');
    lastSource = source;
    lastLiveTargetOffset = liveTargetOffset;
    lastKeepPicture = keepPicture;
    lastBudget = budget;
    lastPreferences = preferences;
    lastMetadata = metadata ?? lastMetadata;
    _preview.end();
    _playsLater = autoPlay;
    _reports.opening(start: start, autoPlay: autoPlay);
    if (onOpen case final hook?) await hook();
  }

  @override
  Future<void> preload(
    PlaybackSource source, {
    required BufferBudget budget,
  }) async {
    _record('preload:${_uriOf(source)}');
    lastPreload = (source: source, budget: budget);
    if (onPreload case final hook?) await hook();
  }

  @override
  Future<bool> goOnFrom(PlaybackSource source) async {
    _record('goOnFrom:${_uriOf(source)}');
    final (openId, call) = (_reports.openId, ++_goOns);
    if (onGoOnFrom case final hook?) await hook();
    final isLast = call == _goOns && openId == _reports.openId;
    if (!canGoOn || !isLast || current.state == PlaybackState.idle) {
      return false;
    }
    lastSource = source;
    return true;
  }

  @override
  Future<void> stop() async {
    _record('stop');
    _letGo();
  }

  void _letGo() {
    _preview.end();
    _later(() => emit(current.stopped()));
  }

  void _loseWindow() {
    const nothingOpen = {PlaybackState.idle, PlaybackState.failed};
    if (!nothingOpen.contains(current.state)) fail(FailureKind.unknown);
  }

  @override
  Future<void> play() async {
    _record('play');
    _later(() => _setPaused(false));
  }

  @override
  Future<void> pause() async {
    _record('pause');
    _later(() => _setPaused(true));
  }

  void _setPaused(bool paused) {
    if (current.isDormant) {
      _playsLater = !paused;
      return;
    }
    final state = current.state;
    if (state == PlaybackState.idle || paused == current.paused) return;
    final playing = !paused && state == PlaybackState.ready;
    emit(
      current.copyWith(
        paused: paused,
        clock: current.clock.stopped().copyWith(playing: playing),
      ),
    );
  }

  @override
  Future<void> seekTo(
    Duration position, {
    SeekMode mode = SeekMode.exact,
  }) async {
    final keyframe = mode == SeekMode.keyframe ? ':keyframe' : '';
    _record('seek:${position.inMilliseconds}$keyframe');
    if (current.isSeekable) emit(current.seeking(position));
  }

  @override
  Future<void> seekToLiveEdge() async {
    _guards.checkLiveEdgeSeek();
    _record('live-edge');
  }

  @override
  Future<void> setScrubbing(bool active) async {
    _guards.checkScrubbing(active);
    _record('scrubbing:$active');
  }

  @override
  Future<Uint8List?> seekPreview(
    Duration position, {
    required int maxWidth,
  }) async {
    _record('preview:${position.inMilliseconds}:$maxWidth');
    final wanted = lastOptions?.seekPreviews ?? false;
    if (!wanted || !_capabilities.seekPreviews) return null;
    return _preview.ask(Future.value(pictureAt?.call(position)));
  }

  @override
  Future<void> frameStep({bool backward = false}) async {
    _guards.checkFrameStep();
    _record('frame-step:${backward ? 'backward' : 'forward'}');
    _later(() => _setPaused(true));
  }

  @override
  Future<void> setRate(double rate) async {
    _guards.checkRate(rate);
    _record('rate:$rate');
    _later(outlivesOpen: true, () {
      final clock = current.clock;
      emit(
        current.copyWith(
          clock: clock.stopped().copyWith(rate: rate, playing: clock.playing),
        ),
      );
    });
  }

  @override
  Future<void> setVolume(double volume) async {
    _guards.checkVolume(volume);
    _record('volume:$volume');
    _later(outlivesOpen: true, () => emit(current.copyWith(volume: volume)));
  }

  @override
  Future<void> selectTrack(TrackRef track) async {
    _record('track:${track.type.name}:${track.id}');
    if (track.type == TrackType.text) _textPicks++;
  }

  @override
  Future<void> selectSecondarySubtitle(TrackRef? track) async {
    _guards.checkSecondarySubtitle(track);
    _record('secondary:${track?.id ?? 'none'}');
  }

  @override
  Future<bool> addSubtitle(ExternalSubtitle subtitle) async {
    _guards.checkAddSubtitle();
    _record('subtitle:${subtitle.uri}');
    final (openId, pick) = (_reports.openId, ++_textPicks);
    if (onAddSubtitle case final hook?) await hook();
    if (!canReadSubtitles || openId != _reports.openId) return false;
    final ref = TrackRef(TrackType.text, '${subtitle.uri}');
    if (tracks.any((track) => track.ref == ref)) return true;
    final isSelected = pick == _textPicks;
    setTracks([
      for (final track in tracks)
        track.ref.type == TrackType.text && isSelected
            ? track.withSelected(false)
            : track,
      TrackInfo(
        ref: ref,
        label: subtitle.label ?? '',
        language: subtitle.language,
        flags: const {TrackFlag.external},
        selected: isSelected,
      ),
    ]);
    return true;
  }

  @override
  Future<void> setSubtitleStyle(SubtitleStyle style) async {
    _record('style');
    lastStyle = style;
  }

  @override
  Future<void> setSubtitleInsets({
    double bottomFraction = 0,
    double leftFraction = 0,
    double rightFraction = 0,
  }) async => _record(
    leftFraction == 0 && rightFraction == 0
        ? 'insets:$bottomFraction'
        : 'insets:$bottomFraction:$leftFraction:$rightFraction',
  );

  @override
  Future<void> setSubtitleEncoding(String? charset) async {
    _guards.checkSubtitleEncoding();
    _record('encoding:${charset ?? 'auto'}');
  }

  @override
  Future<void> setDelays({
    Duration audio = Duration.zero,
    Duration subtitles = Duration.zero,
  }) async {
    _guards.checkDelays(audio: audio, subtitles: subtitles);
    _record('delays:${audio.inMilliseconds}:${subtitles.inMilliseconds}');
  }

  @override
  Future<void> setVideoFit(VideoFit fit) async {
    _guards.checkVideoFit(fit);
    _record('fit:${fit.name}');
  }

  @override
  Future<void> setVideoTransform({
    double scale = 1,
    double panX = 0,
    double panY = 0,
  }) async {
    _guards.checkVideoTransform(scale: scale, panX: panX, panY: panY);
    _record('transform:$scale:$panX:$panY');
  }

  @override
  Future<bool> enterPictureInPicture() async {
    _guards.checkPictureInPicture();
    _record('pip');
    return true;
  }

  @override
  Future<void> setAutoPip(bool enabled) async {
    _guards.checkAutoPip(enabled);
    _record('auto-pip:$enabled');
  }

  @override
  Future<void> setBackgroundPlayback(bool enabled) async {
    _guards.checkBackgroundPlayback(enabled);
    _record('background:$enabled');
  }

  @override
  Future<void> setMediaMetadata(MediaMetadata? metadata) async {
    _record('metadata:${metadata?.title ?? 'none'}');
    lastMetadata = metadata;
  }

  @override
  Future<PlaybackStats> stats() async {
    _guards.checkStats();
    statsAsked++;
    await onStats?.call();
    return statsNow;
  }

  @override
  Widget buildSurface(BuildContext context) =>
      const SizedBox.expand(key: surfaceKey);

  @override
  Future<void> dispose() async {
    _record('dispose');
    _window?._isUp = false;
    _preview.end();
    _reports.close();
    for (final stream in [?_osd?._input, ?_window?._events]) {
      unawaited(stream.close());
    }
  }

  void _checkAlive() {
    if (isDisposed) throw StateError('The player engine is disposed');
  }

  void _record(String call) {
    _checkAlive();
    calls.add(call);
  }

  static Uri _uriOf(PlaybackSource source) => switch (source) {
    RemoteSource(:final uri) || LocalSource(:final uri) => uri,
    TorrentSource(:final streamUri) => streamUri,
  };
}

/// The [EngineOsd] of a [FakePlayerEngine]. It keeps what is drawn, and types
/// and points as a test tells it to.
final class FakeEngineOsd implements EngineOsd {
  /// The text each layer shows. A cleared layer is gone.
  final Map<int, String> layers = {};

  /// `text-input:<bool>`, `pointer:<ms, or never>` and `picture:<left>:<right>`,
  /// in order.
  final List<String> calls = [];

  final _size = ValueNotifier(const Size(1920, 1080));
  final _scale = ValueNotifier<double>(1);
  final _input = StreamController<OsdInput>.broadcast();

  /// Presses [key] and lets go of it.
  void press(String key, {String? text}) => this
    ..down(key, text: text)
    ..up(key);

  void down(String key, {String? text}) =>
      _input.add(OsdKey(key, OsdKeyPhase.down, text: text));

  /// The system repeats [key], which is still down.
  void repeat(String key, {String? text}) =>
      _input.add(OsdKey(key, OsdKeyPhase.repeat, text: text));

  void up(String key) => _input.add(OsdKey(key, OsdKeyPhase.up));

  void paste(String text) => _input.add(OsdPaste(text));

  void move(double x, double y) => _input.add(OsdPointerMove(x, y));

  void leave() => _input.add(const OsdPointerLeave());

  void resize(Size size) => _size.value = size;

  void rescale(double scale) => _scale.value = scale;

  @override
  ValueListenable<Size> get size => _size;

  @override
  ValueListenable<double> get scale => _scale;

  @override
  Stream<OsdInput> get input => _input.stream;

  @override
  Future<void> draw(int layer, String assEvents) async {
    if (_input.isClosed) return;
    if (assEvents.isEmpty) {
      layers.remove(layer);
    } else {
      layers[layer] = assEvents;
    }
  }

  @override
  Future<void> setTextInput(bool active) async => _record('text-input:$active');

  @override
  Future<void> setPointerAutoHide(Duration? after) async =>
      _record('pointer:${after?.inMilliseconds ?? 'never'}');

  @override
  Future<void> setPictureInsets({
    double leftFraction = 0,
    double rightFraction = 0,
  }) async => _record('picture:$leftFraction:$rightFraction');

  void _record(String call) {
    if (!_input.isClosed) calls.add(call);
  }
}

/// The [EngineWindow] of a [FakePlayerEngine]. A test can also use one alone.
final class FakeEngineWindow implements EngineWindow {
  FakeEngineWindow() : _engine = null;
  FakeEngineWindow._of(this._engine);

  final FakePlayerEngine? _engine;

  /// One entry per call, in order. `test/fake_player_engine_test.dart` pins the
  /// format of each.
  final List<String> calls = [];

  final _events = StreamController<EngineWindowEvent>.broadcast();
  WindowFrame? _frame;
  bool _fullscreen = false;
  bool _maximized = false;
  bool _minimized = false;
  bool _isUp = false;

  /// Whether the system lets the window come up. When it doesn't, what gets
  /// ready fails.
  bool canComeUp = true;

  /// Whether the system says where the window is. Linux doesn't.
  bool tellsFrame = true;

  @override
  bool hasTitleBar = false;

  /// The viewer presses the window's close button.
  void requestClose() => _events.add(const WindowCloseRequested());

  /// The viewer or the system makes the window fullscreen or maximized, or ends
  /// that.
  void change({bool? fullscreen, bool? maximized}) {
    if (fullscreen != null && fullscreen != _fullscreen) {
      _fullscreen = fullscreen;
      _events.add(WindowFullscreenChanged(fullscreen));
    }
    if (maximized != null && maximized != _maximized) {
      _maximized = maximized;
      _events.add(WindowMaximizedChanged(maximized));
    }
  }

  /// The window goes away by itself, and what is open with it.
  void lose() {
    _isUp = false;
    _engine?._loseWindow();
    _events.add(const WindowLost());
  }

  /// Whether the window is up now.
  bool _comeUp() {
    if (_isUp || !canComeUp) return _isUp;
    _isUp = true;
    _minimized = false;
    final osd = _engine?._osd;
    if (osd?.size.value == Size.zero) osd?.resize(const Size(1920, 1080));
    return true;
  }

  @override
  bool get isVisible => _isUp;

  @override
  bool get isFullscreen => _fullscreen;

  @override
  bool get isMaximized => _maximized;

  @override
  Stream<EngineWindowEvent> get events => _events.stream;

  @override
  Future<void> place({
    WindowFrame? frame,
    bool? fullscreen,
    bool? maximized,
    String? title,
  }) async {
    final given = [
      'place',
      if (frame != null)
        'frame=${frame.x},${frame.y},${frame.width}x${frame.height}',
      if (fullscreen != null) 'fullscreen=$fullscreen',
      if (maximized != null) 'maximized=$maximized',
      if (title != null) 'title=$title',
    ];
    _do(given.join(':'), () {
      _frame = frame ?? _frame;
      change(fullscreen: fullscreen, maximized: maximized);
    });
  }

  @override
  Future<void> show() async => _do('show', _comeUp);

  @override
  Future<void> hide() async => _do('hide', () {
    _isUp = false;
    _engine?._letGo();
  });

  @override
  Future<void> focus() async => _do('focus', () => _minimized = false);

  @override
  Future<void> minimize() async => _do('minimize', () => _minimized = _isUp);

  @override
  Future<void> setMaximized(bool maximized) async =>
      _do('maximized:$maximized', () => change(maximized: maximized));

  @override
  Future<void> setFullscreen(bool fullscreen) async =>
      _do('fullscreen:$fullscreen', () => change(fullscreen: fullscreen));

  @override
  Future<void> setStayOnTop(bool enabled) async => _do('stay-on-top:$enabled');

  @override
  Future<void> beginDrag() async => _do('drag');

  @override
  Future<WindowFrame?> frame() async =>
      tellsFrame && _isUp && !_minimized ? _frame : null;

  /// Records [call] and does its [work], unless the engine is disposed.
  void _do(String call, [void Function()? work]) {
    if (_events.isClosed) return;
    calls.add(call);
    work?.call();
  }
}
