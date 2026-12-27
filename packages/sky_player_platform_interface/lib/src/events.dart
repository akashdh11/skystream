import 'package:meta/meta.dart';

import 'capabilities.dart';
import 'subtitles.dart';
import 'tracks.dart';
import 'value_type.dart';

/// Why playback failed.
enum FailureKind {
  /// The file or manifest is broken, or is not media.
  source,

  /// The connection failed, or the server answered with an error other than
  /// 403 or 410.
  network,

  /// The server sends this file only from its start, and the engine was asked
  /// for another place. The same link plays from its beginning.
  ///
  /// It is said of an `open` with a start, and of a connection that broke in
  /// mid-film when the server answers the request for the rest with the whole
  /// file. Not of a seek after the first picture: the film would be lost for it.
  /// It is said, too, of a film that only ever begins at its start, once the
  /// system has taken its decoder or its network while the app was out of sight.
  /// It is never recoverable.
  wholeFileOnly,

  /// The server speaks no TLS version that the engine's own network code knows,
  /// as one with TLS 1.3 alone does for Android before version 10. The same link
  /// may play through the app's proxy (`ProxyReason.tls`).
  ///
  /// It is said at once, and never recoverable. A certificate that is wrong or
  /// has run out is [network].
  tls,

  /// The server answered 403 or 410 for the media itself, or a web page came in its
  /// place. While the film plays it may also be a 404.
  expired,

  /// No decoder could play a track.
  decoder,

  /// Keys are missing or wrong, or the licence request failed.
  drm,

  /// This engine cannot play this kind of source.
  unsupported,

  /// Anything else.
  unknown,
}

/// A command from the system's media controls or a remote.
enum RemoteAction {
  play,
  pause,
  next,
  previous,
  seekForward,
  seekBackward,
  seekTo,
  stop,
}

/// Something that happens once. State that lasts is in the snapshot, and the
/// snapshot of a change is sent before the event that tells of it.
@immutable
sealed class PlayerEvent with ValueType {
  const PlayerEvent();

  /// Whether it tells of the source that is open. The other events tell of the
  /// player, and go on arriving after another `open` (rule 2).
  bool get isAboutSource => switch (this) {
    Failed() ||
    Ended() ||
    TracksChanged() ||
    VideoSizeChanged() ||
    CuesChanged() ||
    DecoderSelected() ||
    SoundMissing() => true,
    PipChanged() || RemoteCommand() || CapabilitiesChanged() => false,
  };
}

final class Failed extends PlayerEvent {
  const Failed({
    required this.kind,
    required this.message,
    this.recoverable = false,
    this.httpStatus,
  });

  final FailureKind kind;

  /// What went wrong, for the logs and the details view. It holds no address
  /// and no header, since those can carry a token. `withoutAddresses` takes the
  /// addresses out of a player's own text.
  final String message;

  /// True when the engine is already retrying by itself, so the app should
  /// only tell the viewer. False means the engine has given up on this source.
  /// After a recoverable failure the engine plays on, or says one [Failed] that
  /// isn't recoverable.
  final bool recoverable;
  final int? httpStatus;

  @override
  List<Object?> get fields => [kind, message, recoverable, httpStatus];

  @override
  String toString() =>
      'Failed(${kind.name}, recoverable: $recoverable, '
      'http: $httpStatus, $message)';
}

final class Ended extends PlayerEvent {
  const Ended();

  @override
  List<Object?> get fields => const [];
}

/// What is open has other tracks now, or others of them are selected.
final class TracksChanged extends PlayerEvent {
  const TracksChanged(this.tracks);
  final List<TrackInfo> tracks;

  @override
  List<Object?> get fields => [tracks];
}

/// The picture's size as it is shown changed. See `PlayerSnapshot.videoWidth`.
final class VideoSizeChanged extends PlayerEvent {
  const VideoSizeChanged(this.width, this.height);
  final int width;
  final int height;

  @override
  List<Object?> get fields => [width, height];
}

/// The text subtitles to show now, for the app to draw. Each event holds both
/// tracks, and an empty list clears that track. Sent only by engines whose
/// `rendersTextSubtitles` is false.
final class CuesChanged extends PlayerEvent {
  const CuesChanged(this.cues, {this.secondaryCues = const []});
  final List<TextCue> cues;

  /// Those of the track `PlayerEngine.selectSecondarySubtitle` chose.
  final List<TextCue> secondaryCues;

  @override
  List<Object?> get fields => [cues, secondaryCues];
}

final class DecoderSelected extends PlayerEvent {
  const DecoderSelected({
    required this.type,
    required this.name,
    required this.hardware,
  });

  final TrackType type;
  final String name;
  final bool hardware;

  @override
  List<Object?> get fields => [type, name, hardware];
}

/// The source has sound, and none of it can be had: its server refuses those
/// parts, or gives nothing, while the picture plays on without. Said once in
/// each open, and only when the engine has given up trying. A source that never
/// had any sound isn't one of these.
final class SoundMissing extends PlayerEvent {
  const SoundMissing();

  @override
  List<Object?> get fields => const [];
}

final class PipChanged extends PlayerEvent {
  const PipChanged(this.active);
  final bool active;

  @override
  List<Object?> get fields => [active];
}

final class RemoteCommand extends PlayerEvent {
  const RemoteCommand(this.action, {this.position, this.handled = false});
  final RemoteAction action;

  /// The target, for `seekTo`.
  final Duration? position;

  /// True when the engine has already carried the command out, so the app only
  /// follows it. False means nothing happens unless the app acts.
  final bool handled;

  @override
  List<Object?> get fields => [action, position, handled];
}

/// What the engine can do changed, for example because another route inside
/// it now plays the stream. `PlayerEngine.capabilities` has changed by then.
final class CapabilitiesChanged extends PlayerEvent {
  const CapabilitiesChanged(this.capabilities);
  final EngineCapabilities capabilities;

  @override
  List<Object?> get fields => [capabilities];
}
