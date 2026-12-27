import 'package:meta/meta.dart';

import 'value_type.dart';

/// CloudStream's five software-decoding modes, plus automatic.
///
/// An engine without a mixed mode reads `swPlusHw` as software only: that is
/// the mode to ask for when hardware decoding failed or is switched off.
enum DecoderMode {
  auto,
  hwPlusSw,
  swPlusHw,
  hwOnly,
  hwPreferSwAudio,
  hwPreferHwAudio,
}

enum PassthroughMode { auto, off }

/// Whether the display's refresh rate follows the video's frame rate.
enum FrameRateMatching { off, seamlessOnly, always }

/// How HDR is shown on an SDR screen. Used by the desktop engine.
enum ToneMapping { auto, bt2390, spline, hable, mobius, reinhard, bt2446a }

enum DeinterlaceMode { auto, on, off }

/// A dynamic range compressor for the sound. The defaults are CloudStream's.
@immutable
final class AudioCompressor with ValueType {
  const AudioCompressor({
    this.thresholdDb = -24,
    this.ratio = 8,
    this.attackMs = 5,
    this.releaseMs = 400,
    this.makeupDb = 12,
  });

  final double thresholdDb;
  final double ratio;
  final double attackMs;
  final double releaseMs;
  final double makeupDb;

  @override
  List<Object?> get fields => [
    thresholdDb,
    ratio,
    attackMs,
    releaseMs,
    makeupDb,
  ];
}

/// Settings for the whole engine, not for one stream. See `PlayerEngine.configure`.
@immutable
final class EngineOptions with ValueType {
  const EngineOptions({
    this.decoderMode = DecoderMode.auto,
    this.passthrough = PassthroughMode.auto,
    this.tunneling = false,
    this.frameRateMatching = FrameRateMatching.seamlessOnly,
    this.toneMapping = ToneMapping.auto,
    this.deinterlace = DeinterlaceMode.auto,
    this.compressor,
    this.dohUrl,
    this.dohAddresses = const [],
    this.seekPreviews = false,
  });

  final DecoderMode decoderMode;
  final PassthroughMode passthrough;
  final bool tunneling;
  final FrameRateMatching frameRateMatching;
  final ToneMapping toneMapping;
  final DeinterlaceMode deinterlace;

  /// Null means off. When set, the engine decodes to PCM, so there is no
  /// passthrough.
  final AudioCompressor? compressor;

  /// The DNS-over-HTTPS resolver. Null means the system's DNS. It is there for
  /// viewers whose DNS is blocked, not to hide what they watch: where it can't be
  /// used, or has no answer within five seconds, the engine asks the system's
  /// DNS, as the app does.
  final Uri? dohUrl;

  /// The IP addresses its operator publishes for the resolver in [dohUrl], as
  /// text. With them the engine reaches the resolver also where the system's DNS
  /// blocks its name. TLS is still checked against the name in [dohUrl]. Used
  /// only together with [dohUrl], and only by an engine with
  /// `EngineCapabilities.dnsOverHttps`.
  final List<String> dohAddresses;

  /// Whether the app will ask for `PlayerEngine.seekPreview`. The engine may
  /// then read pictures ahead while the connection is idle. When false it spends
  /// nothing on them.
  final bool seekPreviews;

  @override
  List<Object?> get fields => [
    decoderMode,
    passthrough,
    tunneling,
    frameRateMatching,
    toneMapping,
    deinterlace,
    compressor,
    dohUrl,
    dohAddresses,
    seekPreviews,
  ];
}

/// Which subtitle shows when a stream opens.
enum SubtitleSelection {
  /// The first track in one of [TrackPreferences.subtitleLanguages], a full one
  /// before a forced one. Else the one the stream marks as its default. Else
  /// none.
  auto,

  /// None.
  off,

  /// A forced track in the language of the sound. Else none.
  forcedOnly,
}

/// Which tracks the engine picks when a stream opens.
@immutable
final class TrackPreferences with ValueType {
  const TrackPreferences({
    this.audioLanguages = const [],
    this.subtitleLanguages = const [],
    this.subtitles = SubtitleSelection.auto,
    this.avoidCommentary = true,
    this.maxVideoHeight,
  });

  /// Language tags, best first.
  final List<String> audioLanguages;
  final List<String> subtitleLanguages;
  final SubtitleSelection subtitles;

  /// Whether a commentary track is passed over where there is another.
  final bool avoidCommentary;

  /// The tallest picture automatic quality may take, in pixels: the viewer's
  /// limit for this network, or what the running film had to step down to. Where
  /// every quality is taller, it takes the lowest. A quality picked with
  /// `selectTrack` may be taller. Null means no limit of the app's: what the
  /// screen and the decoders have use for is the engine's to know.
  final int? maxVideoHeight;

  @override
  List<Object?> get fields => [
    audioLanguages,
    subtitleLanguages,
    subtitles,
    avoidCommentary,
    maxVideoHeight,
  ];
}

/// What the system's media controls show and offer.
@immutable
final class MediaMetadata with ValueType {
  const MediaMetadata({
    required this.title,
    this.subtitle,
    this.artwork,
    this.duration,
    this.hasNext = false,
    this.hasPrevious = false,
    this.canSeek = true,
  });

  final String title;
  final String? subtitle;
  final Uri? artwork;
  final Duration? duration;

  /// Whether the controls offer the next episode. A press arrives as
  /// `RemoteCommand(RemoteAction.next)`.
  final bool hasNext;

  /// Whether the controls offer the previous episode.
  final bool hasPrevious;

  /// Whether the controls may offer a seek, which they do only while
  /// `PlayerSnapshot.isSeekable` is true as well (rule 16). False for a server
  /// that sends a file only from its start: a far jump would never arrive.
  final bool canSeek;

  @override
  List<Object?> get fields => [
    title,
    subtitle,
    artwork,
    duration,
    hasNext,
    hasPrevious,
    canSeek,
  ];
}

enum SeekMode { exact, keyframe }

/// How the picture fills its area. `stretch` ignores the aspect ratio.
enum VideoFit { fit, crop, stretch, original }
