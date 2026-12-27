// The bridge between Dart and the Android and Apple engines. After a change, from
// this package's folder:
//   dart run pigeon --input pigeons/messages.dart
//   dart format lib/src/pigeon/messages.g.dart
//
// The names are the port's own, where the docs are. A value the port leaves out is
// null here. Times are in milliseconds.
import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(
  PigeonOptions(
    dartOut: 'lib/src/pigeon/messages.g.dart',
    dartPackageName: 'sky_player_platform_interface',
    kotlinOut: '../sky_player_android/android/src/main/kotlin/dev/akash/skyplayer/pigeon/Messages.g.kt',
    kotlinOptions: KotlinOptions(package: 'dev.akash.skyplayer.pigeon'),
    swiftOut: '../sky_player_darwin/darwin/sky_player_darwin/Sources/sky_player_darwin/pigeon/Messages.g.swift',
  ),
)
enum SourceKindMessage { remote, torrent, local }

enum MediaTypeMessage { hls, dash, progressive }

enum DrmSchemeMessage { none, clearKey, widevine }

class SubtitleMessage {
  SubtitleMessage({
    required this.uri,
    required this.headers,
    this.language,
    this.label,
    this.charset,
    this.mimeType,
  });
  String uri;
  Map<String, String> headers;
  String? language;
  String? label;
  String? charset;
  String? mimeType;
}

/// A torrent or a local file has only [kind], [uri] and [subtitles]; its
/// [mediaType] is progressive.
class SourceMessage {
  SourceMessage({
    required this.kind,
    required this.uri,
    required this.mediaType,
    required this.headers,
    required this.clearKeys,
    required this.drm,
    required this.licenseHeaders,
    required this.subtitles,
    this.licenseUri,
    this.interceptorHandle,
    this.isLiveHint,
    required this.isKnownFilm,
  });
  SourceKindMessage kind;
  String uri;
  MediaTypeMessage mediaType;
  Map<String, String> headers;
  Map<String, String> clearKeys;
  DrmSchemeMessage drm;
  Map<String, String> licenseHeaders;
  List<SubtitleMessage> subtitles;
  String? licenseUri;
  String? interceptorHandle;
  bool? isLiveHint;
  bool isKnownFilm;
}

class BudgetMessage {
  BudgetMessage({
    required this.maxBytes,
    required this.minBufferMs,
    required this.maxBufferMs,
    required this.startBufferMs,
    required this.afterRebufferMs,
    required this.backBufferMs,
    required this.diskCacheBytes,
  });
  int maxBytes;
  int minBufferMs;
  int maxBufferMs;
  int startBufferMs;
  int afterRebufferMs;
  int backBufferMs;
  int diskCacheBytes;
}

enum SubtitleSelectionMessage { auto, off, forcedOnly }

class TrackPreferencesMessage {
  TrackPreferencesMessage({
    required this.audioLanguages,
    required this.subtitleLanguages,
    required this.subtitles,
    required this.avoidCommentary,
    this.maxVideoHeight,
  });
  List<String> audioLanguages;
  List<String> subtitleLanguages;
  SubtitleSelectionMessage subtitles;
  bool avoidCommentary;
  int? maxVideoHeight;
}

class MediaMetadataMessage {
  MediaMetadataMessage({
    required this.title,
    required this.hasNext,
    required this.hasPrevious,
    this.subtitle,
    this.artworkUri,
    this.durationMs,
    this.canSeek = true,
  });
  String title;
  bool hasNext;
  bool hasPrevious;
  String? subtitle;
  String? artworkUri;
  int? durationMs;

  /// False: the system's controls offer no seek, and one that comes all the same
  /// is dropped.
  bool canSeek;
}

class OpenRequest {
  OpenRequest({
    required this.openId,
    required this.source,
    required this.autoPlay,
    required this.budget,
    required this.preferences,
    this.startMs,
    this.metadata,
    this.liveTargetOffsetMs,
    required this.keepPicture,
  });

  /// Counts up with each open of a player. Every snapshot and event carries the
  /// id of the open it belongs to, so Dart can drop what comes late.
  int openId;
  SourceMessage source;
  bool autoPlay;
  BudgetMessage budget;
  TrackPreferencesMessage preferences;
  int? startMs;

  /// Null keeps what `setMediaMetadata` set last.
  MediaMetadataMessage? metadata;
  int? liveTargetOffsetMs;
  bool keepPicture;
}

enum DecoderModeMessage {
  auto,
  hwPlusSw,
  swPlusHw,
  hwOnly,
  hwPreferSwAudio,
  hwPreferHwAudio,
}

enum PassthroughModeMessage { auto, off }

enum FrameRateMatchingMessage { off, seamlessOnly, always }

enum ToneMappingMessage {
  auto,
  bt2390,
  spline,
  hable,
  mobius,
  reinhard,
  bt2446a,
}

enum DeinterlaceModeMessage { auto, on, off }

class CompressorMessage {
  CompressorMessage({
    required this.thresholdDb,
    required this.ratio,
    required this.attackMs,
    required this.releaseMs,
    required this.makeupDb,
  });
  double thresholdDb;
  double ratio;
  double attackMs;
  double releaseMs;
  double makeupDb;
}

class OptionsMessage {
  OptionsMessage({
    required this.decoderMode,
    required this.passthrough,
    required this.tunneling,
    required this.frameRateMatching,
    required this.toneMapping,
    required this.deinterlace,
    required this.seekPreviews,
    required this.dohAddresses,
    this.compressor,
    this.dohUrl,
  });
  DecoderModeMessage decoderMode;
  PassthroughModeMessage passthrough;
  bool tunneling;
  FrameRateMatchingMessage frameRateMatching;
  ToneMappingMessage toneMapping;
  DeinterlaceModeMessage deinterlace;
  bool seekPreviews;
  List<String> dohAddresses;
  CompressorMessage? compressor;
  String? dohUrl;
}

enum SubtitleEdgeMessage { none, outline, dropShadow, raised, depressed }

enum SubtitleAlignmentMessage { left, center, right }

enum AssRenderingMessage { fileStyle, appStyle }

class SubtitleStyleMessage {
  SubtitleStyleMessage({
    required this.fontScale,
    required this.bold,
    required this.italic,
    required this.textArgb,
    required this.edge,
    required this.edgeArgb,
    required this.edgeSize,
    required this.backgroundArgb,
    required this.backgroundRadius,
    required this.windowArgb,
    required this.bottomOffsetFraction,
    required this.assRendering,
    this.fontFamily,
    this.alignment,
  });
  double fontScale;
  bool bold;
  bool italic;
  int textArgb;
  SubtitleEdgeMessage edge;
  int edgeArgb;
  double edgeSize;
  int backgroundArgb;
  double backgroundRadius;
  int windowArgb;
  double bottomOffsetFraction;
  AssRenderingMessage assRendering;
  String? fontFamily;
  SubtitleAlignmentMessage? alignment;
}

enum TrackTypeMessage { video, audio, text }

enum TrackFlagMessage {
  isDefault,
  forced,
  commentary,
  hearingImpaired,
  external,
}

class TrackMessage {
  TrackMessage({
    required this.type,
    required this.id,
    required this.label,
    required this.flags,
    required this.selected,
    this.language,
    this.codec,
    this.width,
    this.height,
    this.frameRate,
    this.bitrate,
    this.channels,
    this.hdr,
  });
  TrackTypeMessage type;
  String id;
  String label;
  List<TrackFlagMessage> flags;
  bool selected;
  String? language;
  String? codec;
  int? width;
  int? height;
  double? frameRate;
  int? bitrate;
  int? channels;
  String? hdr;
}

enum PlaybackStateMessage { idle, opening, buffering, ready, ended, failed }

/// A `PlayerSnapshot`. Dart notes the time when it arrives, so send it as soon as
/// [positionMs] is read.
class SnapshotMessage {
  SnapshotMessage({
    required this.openId,
    required this.seekId,
    required this.state,
    required this.paused,
    required this.positionMs,
    required this.playing,
    required this.rate,
    required this.durationMs,
    required this.bufferedMs,
    required this.isSeekable,
    required this.isLive,
    required this.atLiveEdge,
    required this.volume,
    required this.route,
    this.seekableStartMs,
    this.seekableEndMs,
    this.liveOffsetMs,
    this.videoWidth,
    this.videoHeight,
    this.bufferedFromMs,
    this.isDormant,
  });

  /// The [OpenRequest.openId] of what is open, or was last. Zero before the
  /// first open.
  int openId;

  /// The number of the last `seekTo` the player has taken. Zero before the first
  /// one.
  int seekId;
  PlaybackStateMessage state;
  bool paused;
  int positionMs;

  /// Whether the position moves now.
  bool playing;
  double rate;
  int durationMs;
  int bufferedMs;
  bool isSeekable;
  bool isLive;
  bool atLiveEdge;
  double volume;
  String route;
  int? seekableStartMs;
  int? seekableEndMs;
  int? liveOffsetMs;
  int? videoWidth;
  int? videoHeight;

  /// Null when the player doesn't know it.
  int? bufferedFromMs;

  /// Whether the player has put down what is open, for as long as nobody watches
  /// or listens. Null counts as false, for a player that never does this.
  bool? isDormant;
}

/// Beside each kind: the fields of [EventMessage] it fills. The end of a source
/// has none, since the state `ended` tells of it.
enum EventKindMessage {
  /// `failureKind`, `message`, `recoverable`, and `httpStatus` if there is one.
  /// No address and no header in `message`.
  failed,

  /// `tracks`: all of them.
  tracksChanged,

  /// `width`, `height`.
  videoSizeChanged,

  /// `cues`, and `secondaryCues` while a second subtitle is shown.
  cuesChanged,

  /// `decoderTrackType`, `decoderName`, `decoderHardware`.
  decoderSelected,

  /// `pipActive`.
  pipChanged,

  /// `remoteAction`, `remoteHandled`, and `remotePositionMs` for `seekTo`.
  remoteCommand,

  /// `capabilities`.
  capabilitiesChanged,

  /// Nothing more: `SoundMissing`.
  soundMissing,
}

enum CuePlacementMessage { bottom, middle, top }

class CueSpanMessage {
  CueSpanMessage({
    required this.text,
    required this.bold,
    required this.italic,
    required this.underline,
    this.textArgb,
  });
  String text;
  bool bold;
  bool italic;
  bool underline;
  int? textArgb;
}

class CueMessage {
  CueMessage({required this.spans, required this.placement});
  List<CueSpanMessage> spans;
  CuePlacementMessage placement;
}

enum FailureKindMessage {
  source,
  network,
  wholeFileOnly,
  tls,
  expired,
  decoder,
  drm,
  unsupported,
  unknown,
}

enum RemoteActionMessage {
  play,
  pause,
  next,
  previous,
  seekForward,
  seekBackward,
  seekTo,
  stop,
}

enum HeaderSupportMessage { none, userAgentAndReferer, userAgentAndCookie, all }

enum VideoSelectionMessage { none, pin, cap }

enum VideoFitMessage { fit, crop, stretch, original }

enum SubtitleStyleFieldMessage {
  fontFamily,
  fontScale,
  bold,
  italic,
  textColor,
  edge,
  edgeColor,
  edgeSize,
  background,
  backgroundRadius,
  window,
  alignment,
  bottomOffset,
}

/// An `EngineCapabilities`, without `controlsDrawnByEngine` and `ownsWindow`:
/// both are false for every engine behind this bridge.
class CapabilitiesMessage {
  CapabilitiesMessage({
    required this.name,
    required this.hls,
    required this.dash,
    required this.dashLive,
    required this.dashMultiPeriod,
    required this.clearKey,
    required this.clearKeyMultiKey,
    required this.widevine,
    required this.headers,
    required this.videoInterceptor,
    required this.dnsOverHttps,
    required this.serverCookies,
    required this.authorizationStays,
    required this.byteBudget,
    required this.backBuffer,
    required this.diskCache,
    required this.adaptiveBitrate,
    required this.videoSelection,
    required this.preload,
    required this.keepsPicture,
    required this.seekPreviews,
    required this.scrubbing,
    required this.frameStep,
    required this.liveEdgeSeek,
    required this.dvrWindow,
    required this.minRate,
    required this.maxRate,
    required this.maxVolume,
    required this.audioDelay,
    this.audioDelayMostMs,
    required this.audioPassthrough,
    required this.audioCompressor,
    required this.decoderModes,
    required this.tunneling,
    required this.frameRateMatching,
    required this.toneMapping,
    required this.deinterlace,
    required this.hdrOutput,
    required this.videoFits,
    required this.videoTransform,
    required this.rendersTextSubtitles,
    required this.externalSubtitles,
    required this.externalSubtitlesWithoutReload,
    required this.subtitleStyleFields,
    required this.assStyleOverride,
    required this.subtitleDelay,
    required this.embeddedSubtitleDelay,
    required this.subtitleEncoding,
    required this.secondarySubtitles,
    required this.pip,
    required this.backgroundAudio,
    required this.mediaSession,
    required this.stats,
  });
  String name;
  bool hls;
  bool dash;
  bool dashLive;
  bool dashMultiPeriod;
  bool clearKey;
  bool clearKeyMultiKey;
  bool widevine;
  HeaderSupportMessage headers;
  bool videoInterceptor;
  bool dnsOverHttps;
  bool serverCookies;
  bool authorizationStays;
  bool byteBudget;
  bool backBuffer;
  bool diskCache;
  bool adaptiveBitrate;
  VideoSelectionMessage videoSelection;
  bool preload;
  bool keepsPicture;
  bool seekPreviews;
  bool scrubbing;
  bool frameStep;
  bool liveEdgeSeek;
  bool dvrWindow;
  double minRate;
  double maxRate;
  double maxVolume;
  bool audioDelay;
  int? audioDelayMostMs;
  bool audioPassthrough;
  bool audioCompressor;
  List<DecoderModeMessage> decoderModes;
  bool tunneling;
  bool frameRateMatching;
  bool toneMapping;
  bool deinterlace;
  bool hdrOutput;
  List<VideoFitMessage> videoFits;
  bool videoTransform;
  bool rendersTextSubtitles;
  bool externalSubtitles;
  bool externalSubtitlesWithoutReload;
  List<SubtitleStyleFieldMessage> subtitleStyleFields;
  bool assStyleOverride;
  bool subtitleDelay;
  bool embeddedSubtitleDelay;
  bool subtitleEncoding;
  bool secondarySubtitles;
  bool pip;
  bool backgroundAudio;
  bool mediaSession;
  bool stats;
}

/// A `PlayerEvent`. [EventKindMessage] says which fields belong to its [kind].
class EventMessage {
  EventMessage({
    required this.openId,
    required this.kind,
    this.failureKind,
    this.message,
    this.recoverable,
    this.httpStatus,
    this.tracks,
    this.width,
    this.height,
    this.cues,
    this.secondaryCues,
    this.decoderTrackType,
    this.decoderName,
    this.decoderHardware,
    this.pipActive,
    this.remoteAction,
    this.remotePositionMs,
    this.remoteHandled,
    this.capabilities,
  });

  /// As in [SnapshotMessage.openId].
  int openId;
  EventKindMessage kind;
  FailureKindMessage? failureKind;
  String? message;
  bool? recoverable;
  int? httpStatus;
  List<TrackMessage>? tracks;
  int? width;
  int? height;
  List<CueMessage>? cues;
  List<CueMessage>? secondaryCues;
  TrackTypeMessage? decoderTrackType;
  String? decoderName;
  bool? decoderHardware;
  bool? pipActive;
  RemoteActionMessage? remoteAction;
  int? remotePositionMs;
  bool? remoteHandled;
  CapabilitiesMessage? capabilities;
}

class StatsMessage {
  StatsMessage({
    required this.droppedFrames,
    required this.route,
    required this.extra,
    this.videoDecoder,
    this.audioDecoder,
    this.hardwareVideo,
    this.videoBitrate,
    this.audioBitrate,
    this.bufferedBytes,
    this.renderedFrames,
  });
  int droppedFrames;
  String route;
  Map<String, String> extra;
  String? videoDecoder;
  String? audioDecoder;
  bool? hardwareVideo;
  int? videoBitrate;
  int? audioBitrate;
  int? bufferedBytes;

  /// Pictures that reached the screen. Null when they can't be counted.
  int? renderedFrames;
}

/// Dart calls these; the native engine answers. Dart has checked the capability
/// each call needs. An error that is thrown is a fault in the engine: it goes to
/// the app's error log, and the app goes on. Only one thrown by [open] becomes a
/// `Failed`.
///
/// Every call runs on the platform's main thread, in the order Dart made it. That
/// is why none is `@async`: Kotlin and Swift would start such a call in a
/// coroutine or a task, and a `stop` right after `open` would overtake it.
@HostApi()
abstract class SkyPlayerHostApi {
  /// Makes a native player and returns its id.
  int create();
  void dispose(int playerId);
  CapabilitiesMessage capabilities(int playerId);
  CapabilitiesMessage capabilitiesFor(int playerId, SourceMessage source);
  void configure(int playerId, OptionsMessage options);

  /// Lets go of what is open, also when it then throws. Takes the request and
  /// starts the work, but waits for none of it.
  void open(int playerId, OpenRequest request);
  void preload(int playerId, SourceMessage source, BudgetMessage budget);

  /// Answers true once the film goes on from [source]. False when it can't, or
  /// a newer [goOnFrom], [open], [stop] or [dispose] comes first.
  @asyncCallback
  bool goOnFrom(int playerId, SourceMessage source);
  void stop(int playerId);
  void play(int playerId);
  void pause(int playerId);

  /// Dart shows the target until a snapshot carries [seekId], the number of its
  /// last seek, or says that the source isn't seekable. So send one as soon as the
  /// seek is taken, also when it changes nothing.
  void seekTo(int playerId, int seekId, int positionMs, bool keyframe);
  void seekToLiveEdge(int playerId);
  void setScrubbing(int playerId, bool active);

  /// Answers null when there is no picture. Dart has stopped waiting for a call
  /// once a newer one, [open], [stop] or [dispose] comes, so drop its work then,
  /// but answer it all the same.
  @asyncCallback
  Uint8List? seekPreview(int playerId, int positionMs, int maxWidth);
  void frameStep(int playerId, bool backward);
  void setRate(int playerId, double rate);
  void setVolume(int playerId, double volume);

  /// [id] is a [TrackMessage.id], or `auto`, or `off`.
  void selectTrack(int playerId, TrackTypeMessage type, String id);
  void selectSecondarySubtitle(int playerId, String? id);

  /// Answers once the track is there and selected, or false when the file can't
  /// be fetched or read, or [open], [stop] or [dispose] comes first.
  @asyncCallback
  bool addSubtitle(int playerId, SubtitleMessage subtitle);
  void setSubtitleStyle(int playerId, SubtitleStyleMessage style);
  void setSubtitleInsets(
    int playerId,
    double bottomFraction,
    double leftFraction,
    double rightFraction,
  );
  void setSubtitleEncoding(int playerId, String? charset);
  void setDelays(int playerId, int audioMs, int subtitleMs);
  void setVideoFit(int playerId, VideoFitMessage fit);
  void setVideoTransform(int playerId, double scale, double panX, double panY);

  /// Answers once picture-in-picture has started, or can't.
  @asyncCallback
  bool enterPictureInPicture(int playerId);
  void setAutoPip(int playerId, bool enabled);
  void setBackgroundPlayback(int playerId, bool enabled);
  void setMediaMetadata(int playerId, MediaMetadataMessage? metadata);
  StatsMessage stats(int playerId);
}

/// The native engine calls these; Dart listens. Call them on the main thread and
/// don't wait for the answer: they arrive in the order they were sent.
@FlutterApi()
abstract class SkyPlayerEventApi {
  @asyncCallback
  void onSnapshot(int playerId, SnapshotMessage snapshot);
  @asyncCallback
  void onEvent(int playerId, EventMessage event);
}
