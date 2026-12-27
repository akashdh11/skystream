import 'package:meta/meta.dart';

import 'value_type.dart';

/// Numbers for the stats view and the logs. Read on demand, never streamed.
@immutable
final class PlaybackStats with ValueType {
  const PlaybackStats({
    this.videoDecoder,
    this.audioDecoder,
    this.hardwareVideo,
    this.renderedFrames,
    this.droppedFrames = 0,
    this.videoBitrate,
    this.audioBitrate,
    this.bufferedBytes,
    this.route = '',
    this.extra = const {},
  });

  final String? videoDecoder;
  final String? audioDecoder;
  final bool? hardwareVideo;

  /// How many pictures have reached the screen. Only its growth says something:
  /// it stands still while the picture does, also when the position goes on.
  /// Null when the engine can't count them.
  final int? renderedFrames;
  final int droppedFrames;

  /// In bits per second.
  final int? videoBitrate;
  final int? audioBitrate;
  final int? bufferedBytes;
  final String route;

  /// Engine-specific values, shown as they are.
  final Map<String, String> extra;

  @override
  List<Object?> get fields => [
    videoDecoder,
    audioDecoder,
    hardwareVideo,
    renderedFrames,
    droppedFrames,
    videoBitrate,
    audioBitrate,
    bufferedBytes,
    route,
    extra,
  ];
}
