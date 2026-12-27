/// The player of a platform that has none.
library;

import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

/// Plays nothing: each source it is given fails at once, as a kind of link that
/// can't be played here. So the viewer gets the player's failed screen, with
/// its way back, where a build has lost its engine.
final class MissingEngine implements PlayerEngine {
  final _reports = EngineReports();

  static const _message = 'this build has no player engine';

  /// It takes whatever it is offered. A source the app goes round for, through
  /// its proxy or not at all, would fail later and for another reason.
  @override
  EngineCapabilities get capabilities => const EngineCapabilities(
    name: 'none',
    hls: true,
    dash: true,
    dashLive: true,
    dashMultiPeriod: true,
    clearKey: true,
    clearKeyMultiKey: true,
    headers: HeaderSupport.all,
    videoInterceptor: true,
    dnsOverHttps: true,
  );

  @override
  Future<EngineCapabilities> capabilitiesFor(PlaybackSource source) async =>
      capabilities;

  @override
  Stream<PlayerSnapshot> get snapshots => _reports.snapshots;
  @override
  PlayerSnapshot get current => _reports.current;
  @override
  Stream<PlayerEvent> get events => _reports.events;
  @override
  List<TrackInfo> get tracks => const [];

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
    _reports
      ..opening(start: start, autoPlay: autoPlay)
      ..show(_reports.current.copyWith(state: PlaybackState.failed))
      ..send(const Failed(kind: FailureKind.unsupported, message: _message));
  }

  @override
  Future<void> stop() async => _reports.show(PlayerSnapshot.idle);
  @override
  Future<void> dispose() async => _reports.close();

  @override
  Widget buildSurface(BuildContext context) => const SizedBox.expand();

  // Nothing is ever open, so there is nothing to do for the rest.

  @override
  Future<void> configure(EngineOptions options) async {}
  @override
  Future<void> preload(
    PlaybackSource source, {
    required BufferBudget budget,
  }) async {}
  @override
  Future<bool> goOnFrom(PlaybackSource source) async => false;
  @override
  Future<void> play() async {}
  @override
  Future<void> pause() async {}
  @override
  Future<void> seekTo(
    Duration position, {
    SeekMode mode = SeekMode.exact,
  }) async {}
  @override
  Future<void> seekToLiveEdge() async {}
  @override
  Future<void> setScrubbing(bool active) async {}
  @override
  Future<Uint8List?> seekPreview(
    Duration position, {
    required int maxWidth,
  }) async => null;
  @override
  Future<void> frameStep({bool backward = false}) async {}
  @override
  Future<void> setRate(double rate) async {}
  @override
  Future<void> setVolume(double volume) async {}
  @override
  Future<void> selectTrack(TrackRef track) async {}
  @override
  Future<void> selectSecondarySubtitle(TrackRef? track) async {}
  @override
  Future<bool> addSubtitle(ExternalSubtitle subtitle) async => false;
  @override
  Future<void> setSubtitleStyle(SubtitleStyle style) async {}
  @override
  Future<void> setSubtitleInsets({
    double bottomFraction = 0,
    double leftFraction = 0,
    double rightFraction = 0,
  }) async {}
  @override
  Future<void> setSubtitleEncoding(String? charset) async {}
  @override
  Future<void> setDelays({
    Duration audio = Duration.zero,
    Duration subtitles = Duration.zero,
  }) async {}
  @override
  Future<void> setVideoFit(VideoFit fit) async {}
  @override
  Future<void> setVideoTransform({
    double scale = 1,
    double panX = 0,
    double panY = 0,
  }) async {}
  @override
  Future<bool> enterPictureInPicture() async => false;
  @override
  Future<void> setAutoPip(bool enabled) async {}
  @override
  Future<void> setBackgroundPlayback(bool enabled) async {}
  @override
  Future<void> setMediaMetadata(MediaMetadata? metadata) async {}
  @override
  Future<PlaybackStats> stats() async => const PlaybackStats();
  @override
  EngineOsd? get osd => null;
  @override
  EngineWindow? get window => null;
}
