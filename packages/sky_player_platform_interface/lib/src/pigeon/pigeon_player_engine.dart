import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter/widgets.dart';

import '../addresses.dart';
import '../buffer_budget.dart';
import '../capabilities.dart';
import '../clock.dart';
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
import 'converters.dart';
import 'messages.g.dart';

/// Builds the widget that shows the native player [playerId].
typedef PigeonSurfaceBuilder = Widget Function(
  BuildContext context,
  int playerId,
);

/// An engine whose player is native code behind the bridge.
///
/// The native side plays. This side checks each call's capability, and keeps the
/// rules that the way between the two would break: what the native side sent
/// before it knew of an `open` or a `seekTo` still arrives after it.
final class PigeonPlayerEngine implements PlayerEngine {
  /// [initialCapabilities] hold until the native player has told its own.
  PigeonPlayerEngine({
    required EngineCapabilities initialCapabilities,
    required this.surfaceBuilder,
    SkyPlayerHostApi? api,
  }) : _capabilities = initialCapabilities,
       _api = api ?? SkyPlayerHostApi() {
    SkyPlayerEventApi.setUp(_router);
    _player = _create();
    unawaited(_askCapabilities());
  }

  final PigeonSurfaceBuilder surfaceBuilder;

  static final _router = _Router();

  final SkyPlayerHostApi _api;
  final _reports = EngineReports();
  final _preview = LatestAsk<Uint8List>();

  /// The native player's id, or null when it could not start. Every call waits
  /// for it, so calls stay in order.
  late final Future<int?> _player;

  /// What [_player] gave, once it has.
  int? _id;

  EngineCapabilities _capabilities;

  /// Whether the native player has told its capabilities by itself. Its answer
  /// to [_askCapabilities] may be an older one.
  bool _toldCapabilities = false;

  /// [EngineOptions.seekPreviews], as last set.
  bool _seekPreviews = false;

  /// What the native player said last, before [_seek] changed it.
  PlayerSnapshot _said = PlayerSnapshot.idle;

  /// Counts the seeks.
  int _seekId = 0;

  /// The last seek, until the native player has taken it.
  ({int id, Duration target})? _seek;

  Future<int?> _create() async {
    final id = await _guarded(null, _api.create);
    if (id != null) {
      _id = id;
      _router.engines[id] = this;
    }
    return id;
  }

  Future<void> _askCapabilities() async {
    final answer = await _ask(null, _api.capabilities);
    if (answer != null && !_toldCapabilities) {
      _adopt(capabilitiesFromMessage(answer));
    }
  }

  void _adopt(EngineCapabilities capabilities) {
    if (capabilities == _capabilities) return;
    _capabilities = capabilities;
    _reports.send(CapabilitiesChanged(capabilities));
  }

  void _onSnapshot(SnapshotMessage message) {
    if (message.openId != _reports.openId) return;
    _said = snapshotFromMessage(message, nowMicros: skyMonotonicMicros());
    // The player has taken the seek. Or it can't: at an end that is final.
    if (message.seekId == _seek?.id || !_said.isSeekable) _seek = null;
    final seek = _seek;
    _reports.show(seek == null ? _said : _said.seeking(seek.target));
  }

  void _onEvent(EventMessage message) {
    final event = eventFromMessage(message);
    if (event.isAboutSource && message.openId != _reports.openId) return;
    if (event is! CapabilitiesChanged) return _reports.send(event);
    _toldCapabilities = true;
    _adopt(event.capabilities);
  }

  /// What the native player answers to [call]. It is [otherwise] when the call
  /// fails, when there is no native player ([open] tells), or when this engine
  /// was disposed meanwhile.
  Future<T> _ask<T>(T otherwise, Future<T> Function(int id) call) async {
    _checkAlive();
    final id = await _player;
    if (id == null || _reports.isClosed) return otherwise;
    return _guarded(otherwise, () => call(id));
  }

  /// Has the native player do [call]. Answers whether it did.
  Future<bool> _tell(Future<void> Function(int id) call) =>
      _ask(false, (id) async {
        await call(id);
        return true;
      });

  /// Answers [otherwise] when [call] throws a native error. That is a fault in
  /// the engine, so it goes to the app's error log. The app never shows its
  /// words.
  static Future<T> _guarded<T>(T otherwise, Future<T> Function() call) async {
    try {
      return await call();
    } on PlatformException catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: _withoutAddresses(error),
          stack: stack,
          library: 'sky_player_platform_interface',
        ),
      );
      return otherwise;
    }
  }

  void _checkAlive() {
    if (_reports.isClosed) throw StateError('The player engine is disposed');
  }

  /// Holds the checks of rule 7. A disposed engine refuses everything first.
  EngineCapabilities get _guards {
    _checkAlive();
    return _capabilities;
  }

  @override
  EngineCapabilities get capabilities => _capabilities;

  @override
  Future<EngineCapabilities> capabilitiesFor(PlaybackSource source) async {
    final answer = await _ask(
      null,
      (id) => _api.capabilitiesFor(id, sourceToMessage(source)),
    );
    return answer == null ? _capabilities : capabilitiesFromMessage(answer);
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
  Future<void> configure(EngineOptions options) {
    _seekPreviews = options.seekPreviews;
    return _tell((id) => _api.configure(id, optionsToMessage(options)));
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
    _preview.end();
    _seek = null;
    final openId = _reports.opening(start: start, autoPlay: autoPlay);
    final opened = await _tell(
      (id) => _api.open(
        id,
        OpenRequest(
          openId: openId,
          source: sourceToMessage(source),
          autoPlay: autoPlay,
          budget: budgetToMessage(budget),
          preferences: preferencesToMessage(preferences),
          startMs: start?.inMilliseconds,
          metadata: metadataToMessage(metadata),
          liveTargetOffsetMs: liveTargetOffset?.inMilliseconds,
          keepPicture: keepPicture,
        ),
      ),
    );
    if (opened || openId != _reports.openId) return;
    _reports
      ..show(
        current.copyWith(
          state: PlaybackState.failed,
          clock: current.clock.stopped(),
        ),
      )
      ..send(
        Failed(
          kind: FailureKind.unknown,
          message: _id == null
              ? 'The native player could not start'
              : 'The native player could not open this source',
        ),
      );
  }

  @override
  Future<void> preload(
    PlaybackSource source, {
    required BufferBudget budget,
  }) async {
    if (!_guards.preload) return;
    await _tell(
      (id) =>
          _api.preload(id, sourceToMessage(source), budgetToMessage(budget)),
    );
  }

  @override
  Future<bool> goOnFrom(PlaybackSource source) async {
    _checkAlive();
    final openId = _reports.openId;
    final goesOn = await _ask(
      false,
      (id) => _api.goOnFrom(id, sourceToMessage(source)),
    );
    return goesOn && openId == _reports.openId;
  }

  @override
  Future<void> stop() {
    _preview.end();
    return _tell(_api.stop);
  }

  @override
  Future<void> play() => _tell(_api.play);

  @override
  Future<void> pause() => _tell(_api.pause);

  @override
  Future<void> seekTo(
    Duration position, {
    SeekMode mode = SeekMode.exact,
  }) async {
    _checkAlive();
    if (!current.isSeekable) return;
    final seek = _seek = (id: ++_seekId, target: position);
    _reports.show(current.seeking(position));
    final taken = await _tell(
      (id) => _api.seekTo(
        id,
        seek.id,
        position.inMilliseconds,
        mode == SeekMode.keyframe,
      ),
    );
    if (taken || seek != _seek) return;
    _seek = null;
    _reports.show(_said);
  }

  @override
  Future<void> seekToLiveEdge() async {
    _guards.checkLiveEdgeSeek();
    await _tell(_api.seekToLiveEdge);
  }

  @override
  Future<void> setScrubbing(bool active) async {
    _guards.checkScrubbing(active);
    await _tell((id) => _api.setScrubbing(id, active));
  }

  @override
  Future<Uint8List?> seekPreview(
    Duration position, {
    required int maxWidth,
  }) async {
    if (!_guards.seekPreviews || !_seekPreviews) return null;
    return _preview.ask(
      _ask(
        null,
        (id) => _api.seekPreview(id, position.inMilliseconds, maxWidth),
      ),
    );
  }

  @override
  Future<void> frameStep({bool backward = false}) async {
    _guards.checkFrameStep();
    await _tell((id) => _api.frameStep(id, backward));
  }

  @override
  Future<void> setRate(double rate) async {
    _guards.checkRate(rate);
    await _tell((id) => _api.setRate(id, rate));
  }

  @override
  Future<void> setVolume(double volume) async {
    _guards.checkVolume(volume);
    await _tell((id) => _api.setVolume(id, volume));
  }

  @override
  Future<void> selectTrack(TrackRef track) => _tell(
    (id) => _api.selectTrack(
      id,
      TrackTypeMessage.values.byName(track.type.name),
      track.id,
    ),
  );

  @override
  Future<void> selectSecondarySubtitle(TrackRef? track) async {
    _guards.checkSecondarySubtitle(track);
    await _tell((id) => _api.selectSecondarySubtitle(id, track?.id));
  }

  @override
  Future<bool> addSubtitle(ExternalSubtitle subtitle) async {
    _guards.checkAddSubtitle();
    return _ask(
      false,
      (id) => _api.addSubtitle(id, subtitleToMessage(subtitle)),
    );
  }

  @override
  Future<void> setSubtitleStyle(SubtitleStyle style) =>
      _tell((id) => _api.setSubtitleStyle(id, styleToMessage(style)));

  @override
  Future<void> setSubtitleInsets({
    double bottomFraction = 0,
    double leftFraction = 0,
    double rightFraction = 0,
  }) => _tell(
    (id) =>
        _api.setSubtitleInsets(id, bottomFraction, leftFraction, rightFraction),
  );

  @override
  Future<void> setSubtitleEncoding(String? charset) async {
    _guards.checkSubtitleEncoding();
    await _tell((id) => _api.setSubtitleEncoding(id, charset));
  }

  @override
  Future<void> setDelays({
    Duration audio = Duration.zero,
    Duration subtitles = Duration.zero,
  }) async {
    _guards.checkDelays(audio: audio, subtitles: subtitles);
    await _tell(
      (id) =>
          _api.setDelays(id, audio.inMilliseconds, subtitles.inMilliseconds),
    );
  }

  @override
  Future<void> setVideoFit(VideoFit fit) async {
    _guards.checkVideoFit(fit);
    await _tell(
      (id) => _api.setVideoFit(id, VideoFitMessage.values.byName(fit.name)),
    );
  }

  @override
  Future<void> setVideoTransform({
    double scale = 1,
    double panX = 0,
    double panY = 0,
  }) async {
    _guards.checkVideoTransform(scale: scale, panX: panX, panY: panY);
    await _tell((id) => _api.setVideoTransform(id, scale, panX, panY));
  }

  @override
  Future<bool> enterPictureInPicture() async {
    _guards.checkPictureInPicture();
    return _ask(false, _api.enterPictureInPicture);
  }

  @override
  Future<void> setAutoPip(bool enabled) async {
    _guards.checkAutoPip(enabled);
    await _tell((id) => _api.setAutoPip(id, enabled));
  }

  @override
  Future<void> setBackgroundPlayback(bool enabled) async {
    _guards.checkBackgroundPlayback(enabled);
    await _tell((id) => _api.setBackgroundPlayback(id, enabled));
  }

  @override
  Future<void> setMediaMetadata(MediaMetadata? metadata) =>
      _tell((id) => _api.setMediaMetadata(id, metadataToMessage(metadata)));

  @override
  Future<PlaybackStats> stats() async {
    _guards.checkStats();
    final stats = await _ask(null, _api.stats);
    return stats == null ? const PlaybackStats() : statsFromMessage(stats);
  }

  @override
  EngineOsd? get osd => null;

  @override
  EngineWindow? get window => null;

  @override
  Widget buildSurface(BuildContext context) => FutureBuilder(
    // Another engine's player must not show here, not even for one frame.
    key: ObjectKey(this),
    future: _player,
    // Known already when the surface moves in the tree: no empty frame then.
    initialData: _id,
    builder: (context, player) => switch (player.data) {
      final id? when !_reports.isClosed => surfaceBuilder(context, id),
      _ => const SizedBox.expand(),
    },
  );

  @override
  Future<void> dispose() async {
    _checkAlive();
    _preview.end();
    _reports.close();
    final id = await _player;
    if (id == null) return;
    _router.engines.remove(id);
    await _guarded(null, () => _api.dispose(id));
  }
}

PlatformException _withoutAddresses(PlatformException error) {
  String? cut(Object? text) =>
      text == null ? null : withoutAddresses(text.toString());
  return PlatformException(
    code: cut(error.code)!,
    message: cut(error.message),
    details: cut(error.details),
    stacktrace: cut(error.stacktrace),
  );
}

/// Hands each native message to the engine it is for. One for the whole app,
/// since the bridge has one channel.
final class _Router implements SkyPlayerEventApi {
  final Map<int, PigeonPlayerEngine> engines = {};

  @override
  Future<void> onSnapshot(int playerId, SnapshotMessage snapshot) async =>
      engines[playerId]?._onSnapshot(snapshot);

  @override
  Future<void> onEvent(int playerId, EventMessage event) async =>
      engines[playerId]?._onEvent(event);
}
