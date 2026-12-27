import 'dart:ui' show Size;

import 'package:flutter/foundation.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

/// Where playback is: the values the player's recovery rules are written
/// against.
enum PlaybackPhase { idle, opening, buffering, playing, paused, ended, error }

/// One report of the engine, as the player reads it: see
/// [PlaybackValue.fromSnapshot].
@immutable
final class PlaybackValue {
  const PlaybackValue({
    this.phase = PlaybackPhase.idle,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.volume = 1.0,
    this.rate = 1.0,
    this.audioDelay = Duration.zero,
    this.subtitleDelay = Duration.zero,
    this.activeAudioId,
    this.activeTextId,
    this.trackRevision = 0,
    this.seekable = false,
    this.live = false,
    this.stalled = false,
    this.videoSize,
    this.windowFraction,
    this.windowStart,
    this.stretch,
    this.buffered,
    this.errorDescription,
    this.paused = false,
    this.pictured = false,
    this.moving = false,
  });

  /// The value a port snapshot stands for. [carried] gives what a snapshot
  /// does not carry: the delays, the tracks that are on, the revision, the
  /// last failure's text, and of a dormant engine whether it was [paused]
  /// before. [stalled] and [pictured] are the caller's, which has
  /// followed the media since it was opened.
  ///
  /// Once a picture was up, a wait for data is still `playing`: that is what
  /// the wakelock and the recovery rules were written for. [stalled] says that
  /// it stands still.
  factory PlaybackValue.fromSnapshot(
    PlayerSnapshot s, {
    required PlaybackValue carried,
    required bool stalled,
    required bool pictured,
  }) {
    final position = s.clock.anchor;
    final size = switch ((s.videoWidth, s.videoHeight)) {
      (final int width, final int height) => Size(
        width.toDouble(),
        height.toDouble(),
      ),
      _ => null,
    };
    final window = _liveWindow(s);
    return PlaybackValue(
      phase: switch (s.state) {
        PlaybackState.idle => PlaybackPhase.idle,
        PlaybackState.opening => PlaybackPhase.opening,
        PlaybackState.buffering ||
        PlaybackState.ready when s.paused => PlaybackPhase.paused,
        PlaybackState.buffering when !pictured => PlaybackPhase.buffering,
        PlaybackState.buffering || PlaybackState.ready => PlaybackPhase.playing,
        PlaybackState.ended => PlaybackPhase.ended,
        PlaybackState.failed => PlaybackPhase.error,
      },
      position: position,
      duration: s.isLive && window != null ? window.length : s.duration,
      volume: s.volume,
      rate: s.clock.rate,
      audioDelay: carried.audioDelay,
      subtitleDelay: carried.subtitleDelay,
      activeAudioId: carried.activeAudioId,
      activeTextId: carried.activeTextId,
      trackRevision: carried.trackRevision,
      seekable: s.isSeekable,
      live: s.isLive,
      stalled: stalled,
      videoSize: size,
      windowFraction: window == null
          ? null
          : ((position - window.start).inMicroseconds /
                    window.length.inMicroseconds)
                .clamp(0.0, 1.0),
      windowStart: window?.start,
      stretch: _stretch(s),
      buffered: s.buffered,
      errorDescription: carried.errorDescription,
      paused: s.isDormant ? carried.paused : s.paused,
      pictured: pictured,
      moving: s.clock.playing,
    );
  }

  /// What the viewer can go back and forth in. It ends where the engine goes
  /// back to live: what lies past that, some seconds the server has already
  /// listed, would only run dry.
  static ({Duration start, Duration length})? _liveWindow(PlayerSnapshot s) {
    final start = s.seekableStart;
    final end = s.seekableEnd;
    if (start == null || end == null || end - start < _shortestWindow) {
      return null;
    }
    var length = end - start;
    if (s.liveOffset case final behind?) {
      // The start moves on by whole segments and live with the clock, so this
      // swings by a segment. The window stays all the same.
      final toLive = s.clock.anchor + behind - start;
      if (toLive < length) length = toLive < _leastBack ? _leastBack : toLive;
    }
    return (start: start, length: length);
  }

  /// What of a film in the making is there. A channel that isn't known for one
  /// yet looks the same, so it has to be as long as a window.
  static ({Duration from, Duration to})? _stretch(PlayerSnapshot s) {
    final from = s.seekableStart;
    final to = s.seekableEnd;
    if (s.isLive || s.duration > Duration.zero || !s.isSeekable) return null;
    if (from == null || to == null || to - from < _shortestWindow) return null;
    return (from: from, to: to);
  }

  /// What a server has to list for a window. The length of its list stays much
  /// the same, and this lies between the two that are common, four segments of
  /// six seconds and five, so that no window comes and goes with a segment.
  static const _shortestWindow = Duration(seconds: 27);

  /// The least a window is long: one step back.
  static const _leastBack = Duration(seconds: 10);

  final PlaybackPhase phase;

  /// Where playback is. During a seek it is where that goes.
  final Duration position;

  /// The length, or for a live stream with a window, the window's length. Zero
  /// when it is not known.
  final Duration duration;

  /// 1.0 is 100 %.
  final double volume;
  final double rate;

  /// Positive makes the sound later.
  final Duration audioDelay;

  /// Positive makes the subtitles later.
  final Duration subtitleDelay;

  /// The id of the audio track that is on (`TrackRef.id`), or null.
  final String? activeAudioId;

  /// The id of the text track that is on, or null for none.
  final String? activeTextId;

  /// Moves whenever the track list changes.
  final int trackRevision;
  final bool seekable;
  final bool live;

  /// Playback stopped making progress while it should be running: the spinner.
  final bool stalled;

  /// The size the picture is shown in, whichever way up it is stored. Null
  /// until the engine knows it.
  final Size? videoSize;

  /// Where playback is in a live window, 0..1, or null with no window.
  final double? windowFraction;

  /// Where that window begins, as a [position]. All of it plays, up to live at
  /// its end. Null with no window.
  final Duration? windowStart;

  /// From where to where steps go while nobody knows a length: what is there by
  /// now of a film in the making, as [position]s. It is no part of anything, so
  /// a bar can't show it. Null once there is a [duration], and for a live stream.
  final ({Duration from, Duration to})? stretch;

  /// How far the forward buffer reaches, when the engine says.
  final Duration? buffered;

  /// What the engine last said of a failure of what is open. [hasError] tells
  /// whether it gave up: it may be trying again by itself.
  final String? errorDescription;

  /// Whether playback stays still until it is told to play. It is known while
  /// a source still opens, which [phase] can't say. The pause of an engine that
  /// has put the film down for want of a viewer is none: [phase] says it, and
  /// this stays as it was.
  final bool paused;

  /// Whether the engine has said that this media's picture is up.
  final bool pictured;

  /// Whether the position moves by itself now. Not during a seek or a stall.
  final bool moving;

  bool get isPlaying => phase == PlaybackPhase.playing;
  bool get isBuffering => phase == PlaybackPhase.buffering;

  /// Playing or filling.
  bool get isRunning => isPlaying || isBuffering;

  /// Nothing to show for now: it opens, it fills, or it stands still.
  bool get isWaiting =>
      phase == PlaybackPhase.opening || isBuffering || stalled;

  /// Opening, and playing by itself once it is open.
  bool get opensPlaying => phase == PlaybackPhase.opening && !paused;
  bool get hasError => phase == PlaybackPhase.error;

  /// This value with the given fields changed. A null keeps the old one:
  /// [withNoActiveAudio] and [withNoActiveText] take a track away.
  PlaybackValue copyWith({
    PlaybackPhase? phase,
    Duration? position,
    Duration? duration,
    double? volume,
    double? rate,
    Duration? audioDelay,
    Duration? subtitleDelay,
    String? activeAudioId,
    String? activeTextId,
    int? trackRevision,
    bool? seekable,
    bool? live,
    bool? stalled,
    Size? videoSize,
    double? windowFraction,
    Duration? windowStart,
    ({Duration from, Duration to})? stretch,
    Duration? buffered,
    String? errorDescription,
    bool? paused,
    bool? pictured,
    bool? moving,
  }) => PlaybackValue(
    phase: phase ?? this.phase,
    position: position ?? this.position,
    duration: duration ?? this.duration,
    volume: volume ?? this.volume,
    rate: rate ?? this.rate,
    audioDelay: audioDelay ?? this.audioDelay,
    subtitleDelay: subtitleDelay ?? this.subtitleDelay,
    activeAudioId: activeAudioId ?? this.activeAudioId,
    activeTextId: activeTextId ?? this.activeTextId,
    trackRevision: trackRevision ?? this.trackRevision,
    seekable: seekable ?? this.seekable,
    live: live ?? this.live,
    stalled: stalled ?? this.stalled,
    videoSize: videoSize ?? this.videoSize,
    windowFraction: windowFraction ?? this.windowFraction,
    windowStart: windowStart ?? this.windowStart,
    stretch: stretch ?? this.stretch,
    buffered: buffered ?? this.buffered,
    errorDescription: errorDescription ?? this.errorDescription,
    paused: paused ?? this.paused,
    pictured: pictured ?? this.pictured,
    moving: moving ?? this.moving,
  );

  PlaybackValue withNoActiveAudio() => _withActive(textId: activeTextId);
  PlaybackValue withNoActiveText() => _withActive(audioId: activeAudioId);

  PlaybackValue _withActive({String? audioId, String? textId}) => PlaybackValue(
    phase: phase,
    position: position,
    duration: duration,
    volume: volume,
    rate: rate,
    audioDelay: audioDelay,
    subtitleDelay: subtitleDelay,
    activeAudioId: audioId,
    activeTextId: textId,
    trackRevision: trackRevision,
    seekable: seekable,
    live: live,
    stalled: stalled,
    videoSize: videoSize,
    windowFraction: windowFraction,
    windowStart: windowStart,
    stretch: stretch,
    buffered: buffered,
    errorDescription: errorDescription,
    paused: paused,
    pictured: pictured,
    moving: moving,
  );

  List<Object?> get _fields => [
    phase,
    position,
    duration,
    volume,
    rate,
    audioDelay,
    subtitleDelay,
    activeAudioId,
    activeTextId,
    trackRevision,
    seekable,
    live,
    stalled,
    videoSize,
    windowFraction,
    windowStart,
    stretch,
    buffered,
    errorDescription,
    paused,
    pictured,
    moving,
  ];

  @override
  bool operator ==(Object other) =>
      other is PlaybackValue && listEquals(other._fields, _fields);

  @override
  int get hashCode => Object.hashAll(_fields);
}
