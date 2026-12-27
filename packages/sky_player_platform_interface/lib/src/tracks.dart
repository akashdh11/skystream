import 'package:meta/meta.dart';

import 'value_type.dart';

enum TrackType { video, audio, text }

enum TrackFlag { isDefault, forced, commentary, hearingImpaired, external }

/// Names one track. The id is the engine's own and is stable for one open.
@immutable
final class TrackRef with ValueType {
  const TrackRef(this.type, this.id);

  /// Let the engine choose: adaptive quality for video, the default for audio.
  const TrackRef.auto(this.type) : id = autoId;

  /// No track of this type. Used to turn subtitles off.
  const TrackRef.off(this.type) : id = offId;

  static const autoId = 'auto';
  static const offId = 'off';

  final TrackType type;
  final String id;

  bool get isAuto => id == autoId;
  bool get isOff => id == offId;

  @override
  List<Object?> get fields => [type, id];

  @override
  String toString() => 'TrackRef(${type.name}:$id)';
}

@immutable
final class TrackInfo with ValueType {
  const TrackInfo({
    required this.ref,
    required this.label,
    this.language,
    this.codec,
    this.width,
    this.height,
    this.frameRate,
    this.bitrate,
    this.channels,
    this.hdr,
    this.flags = const {},
    this.selected = false,
  });

  final TrackRef ref;
  final String label;
  final String? language;
  final String? codec;
  final int? width;
  final int? height;
  final double? frameRate;

  /// In bits per second.
  final int? bitrate;
  final int? channels;

  /// `hdr10`, `hlg` or `dv`. Null for SDR or unknown.
  final String? hdr;
  final Set<TrackFlag> flags;

  /// Whether it plays now. With automatic quality that is the quality of the
  /// moment. A second subtitle track shown beside the first doesn't count.
  final bool selected;

  TrackInfo withSelected(bool selected) => TrackInfo(
    ref: ref,
    label: label,
    language: language,
    codec: codec,
    width: width,
    height: height,
    frameRate: frameRate,
    bitrate: bitrate,
    channels: channels,
    hdr: hdr,
    flags: flags,
    selected: selected,
  );

  @override
  List<Object?> get fields => [
    ref,
    label,
    language,
    codec,
    width,
    height,
    frameRate,
    bitrate,
    channels,
    hdr,
    flags,
    selected,
  ];
}
