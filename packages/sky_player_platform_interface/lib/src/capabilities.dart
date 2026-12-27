import 'package:meta/meta.dart';

import 'options.dart';
import 'value_type.dart';

/// Which request headers an engine can send by itself.
enum HeaderSupport { none, userAgentAndReferer, userAgentAndCookie, all }

/// What choosing a video quality does: nothing, pin that quality, or cap at it.
enum VideoSelection { none, pin, cap }

enum SubtitleStyleField {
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

/// What an engine can do. Every flag is false, and every range is "no range",
/// until the engine says otherwise.
@immutable
final class EngineCapabilities with ValueType {
  const EngineCapabilities({
    required this.name,
    // delivery
    this.hls = false,
    this.dash = false,
    this.dashLive = false,
    this.dashMultiPeriod = false,
    this.clearKey = false,
    this.clearKeyMultiKey = false,
    this.widevine = false,
    this.headers = HeaderSupport.none,
    this.videoInterceptor = false,
    this.dnsOverHttps = false,
    this.serverCookies = false,
    this.authorizationStays = false,
    // buffering and transport
    this.byteBudget = false,
    this.backBuffer = false,
    this.diskCache = false,
    this.adaptiveBitrate = false,
    this.videoSelection = VideoSelection.none,
    this.preload = false,
    this.keepsPicture = false,
    this.seekPreviews = false,
    this.scrubbing = false,
    this.frameStep = false,
    this.liveEdgeSeek = false,
    this.dvrWindow = false,
    this.minRate = 1.0,
    this.maxRate = 1.0,
    // sound
    this.maxVolume = 1.0,
    this.audioDelay = false,
    this.audioDelayMost,
    this.audioPassthrough = false,
    this.audioCompressor = false,
    // picture
    this.decoderModes = const {DecoderMode.auto},
    this.tunneling = false,
    this.frameRateMatching = false,
    this.toneMapping = false,
    this.deinterlace = false,
    this.hdrOutput = false,
    this.videoFits = const {VideoFit.fit},
    this.videoTransform = false,
    // subtitles
    this.rendersTextSubtitles = false,
    this.externalSubtitles = false,
    this.externalSubtitlesWithoutReload = false,
    this.subtitleStyleFields = const {},
    this.assStyleOverride = false,
    this.subtitleDelay = false,
    this.embeddedSubtitleDelay = false,
    this.subtitleEncoding = false,
    this.secondarySubtitles = false,
    // platform
    this.pip = false,
    this.backgroundAudio = false,
    this.mediaSession = false,
    this.stats = false,
    this.controlsDrawnByEngine = false,
    this.ownsWindow = false,
  });

  /// For logs: `media3`, `aether`, `mpv`, `fake`.
  final String name;

  final bool hls;
  final bool dash;
  final bool dashLive;

  /// False means a manifest with several Periods plays its longest Period only.
  final bool dashMultiPeriod;
  final bool clearKey;

  /// True when different keys for different tracks work.
  final bool clearKeyMultiKey;
  final bool widevine;
  final HeaderSupport headers;

  /// True when the engine can run an extension's request interceptor itself.
  final bool videoInterceptor;
  final bool dnsOverHttps;

  /// True when a cookie that a server sets goes back to it with whatever the
  /// source asks for next: a part, a key, a list. It may depend on the source.
  final bool serverCookies;

  /// True when a source's `Authorization` stays with the server it is for. Behind
  /// a playlist or a manifest that is redirected to another server, neither that
  /// server nor what is named there gets it.
  final bool authorizationStays;

  /// True when `BufferBudget.maxBytes` is honoured.
  final bool byteBudget;
  final bool backBuffer;
  final bool diskCache;
  final bool adaptiveBitrate;
  final VideoSelection videoSelection;
  final bool preload;

  /// True when `PlayerEngine.open` can keep the last picture until there is a
  /// new one.
  final bool keepsPicture;

  /// True when `PlayerEngine.seekPreview` can have pictures of what is open.
  /// `EngineOptions.seekPreviews` is what asks for them, and doesn't change this.
  final bool seekPreviews;
  final bool scrubbing;
  final bool frameStep;
  final bool liveEdgeSeek;

  /// True when a live stream's seekable window is reported.
  final bool dvrWindow;
  final double minRate;
  final double maxRate;

  /// 1.0 is 100 %. Above it is boost.
  final double maxVolume;
  final bool audioDelay;

  /// The longest audio delay the engine takes, earlier or later. Null means it
  /// has no limit of its own. A longer one is cut to it, not refused.
  final Duration? audioDelayMost;
  final bool audioPassthrough;
  final bool audioCompressor;

  final Set<DecoderMode> decoderModes;
  final bool tunneling;
  final bool frameRateMatching;
  final bool toneMapping;
  final bool deinterlace;
  final bool hdrOutput;
  final Set<VideoFit> videoFits;
  final bool videoTransform;

  /// True when the engine draws text subtitle tracks itself. False means it
  /// sends `CuesChanged` events and the app draws them.
  final bool rendersTextSubtitles;

  /// True when `PlayerEngine.addSubtitle` works.
  final bool externalSubtitles;

  /// True when adding a subtitle while playing does not reload the stream.
  final bool externalSubtitlesWithoutReload;
  final Set<SubtitleStyleField> subtitleStyleFields;
  final bool assStyleOverride;
  final bool subtitleDelay;

  /// True when the delay also applies to subtitle tracks inside the media.
  final bool embeddedSubtitleDelay;
  final bool subtitleEncoding;
  final bool secondarySubtitles;

  /// True when the engine's own picture-in-picture methods work.
  final bool pip;
  final bool backgroundAudio;
  final bool mediaSession;
  final bool stats;

  /// True when the engine draws the player controls (the desktop engine).
  final bool controlsDrawnByEngine;

  /// True when the engine shows video in a window of its own.
  final bool ownsWindow;

  EngineCapabilities copyWith({
    String? name,
    bool? hls,
    bool? dash,
    bool? dashLive,
    bool? dashMultiPeriod,
    bool? clearKey,
    bool? clearKeyMultiKey,
    bool? widevine,
    HeaderSupport? headers,
    bool? videoInterceptor,
    bool? dnsOverHttps,
    bool? serverCookies,
    bool? authorizationStays,
    bool? byteBudget,
    bool? backBuffer,
    bool? diskCache,
    bool? adaptiveBitrate,
    VideoSelection? videoSelection,
    bool? preload,
    bool? keepsPicture,
    bool? seekPreviews,
    bool? scrubbing,
    bool? frameStep,
    bool? liveEdgeSeek,
    bool? dvrWindow,
    double? minRate,
    double? maxRate,
    double? maxVolume,
    bool? audioDelay,
    Duration? audioDelayMost,
    bool? audioPassthrough,
    bool? audioCompressor,
    Set<DecoderMode>? decoderModes,
    bool? tunneling,
    bool? frameRateMatching,
    bool? toneMapping,
    bool? deinterlace,
    bool? hdrOutput,
    Set<VideoFit>? videoFits,
    bool? videoTransform,
    bool? rendersTextSubtitles,
    bool? externalSubtitles,
    bool? externalSubtitlesWithoutReload,
    Set<SubtitleStyleField>? subtitleStyleFields,
    bool? assStyleOverride,
    bool? subtitleDelay,
    bool? embeddedSubtitleDelay,
    bool? subtitleEncoding,
    bool? secondarySubtitles,
    bool? pip,
    bool? backgroundAudio,
    bool? mediaSession,
    bool? stats,
    bool? controlsDrawnByEngine,
    bool? ownsWindow,
  }) => EngineCapabilities(
    name: name ?? this.name,
    hls: hls ?? this.hls,
    dash: dash ?? this.dash,
    dashLive: dashLive ?? this.dashLive,
    dashMultiPeriod: dashMultiPeriod ?? this.dashMultiPeriod,
    clearKey: clearKey ?? this.clearKey,
    clearKeyMultiKey: clearKeyMultiKey ?? this.clearKeyMultiKey,
    widevine: widevine ?? this.widevine,
    headers: headers ?? this.headers,
    videoInterceptor: videoInterceptor ?? this.videoInterceptor,
    dnsOverHttps: dnsOverHttps ?? this.dnsOverHttps,
    serverCookies: serverCookies ?? this.serverCookies,
    authorizationStays: authorizationStays ?? this.authorizationStays,
    byteBudget: byteBudget ?? this.byteBudget,
    backBuffer: backBuffer ?? this.backBuffer,
    diskCache: diskCache ?? this.diskCache,
    adaptiveBitrate: adaptiveBitrate ?? this.adaptiveBitrate,
    videoSelection: videoSelection ?? this.videoSelection,
    preload: preload ?? this.preload,
    keepsPicture: keepsPicture ?? this.keepsPicture,
    seekPreviews: seekPreviews ?? this.seekPreviews,
    scrubbing: scrubbing ?? this.scrubbing,
    frameStep: frameStep ?? this.frameStep,
    liveEdgeSeek: liveEdgeSeek ?? this.liveEdgeSeek,
    dvrWindow: dvrWindow ?? this.dvrWindow,
    minRate: minRate ?? this.minRate,
    maxRate: maxRate ?? this.maxRate,
    maxVolume: maxVolume ?? this.maxVolume,
    audioDelay: audioDelay ?? this.audioDelay,
    audioDelayMost: audioDelayMost ?? this.audioDelayMost,
    audioPassthrough: audioPassthrough ?? this.audioPassthrough,
    audioCompressor: audioCompressor ?? this.audioCompressor,
    decoderModes: decoderModes ?? this.decoderModes,
    tunneling: tunneling ?? this.tunneling,
    frameRateMatching: frameRateMatching ?? this.frameRateMatching,
    toneMapping: toneMapping ?? this.toneMapping,
    deinterlace: deinterlace ?? this.deinterlace,
    hdrOutput: hdrOutput ?? this.hdrOutput,
    videoFits: videoFits ?? this.videoFits,
    videoTransform: videoTransform ?? this.videoTransform,
    rendersTextSubtitles: rendersTextSubtitles ?? this.rendersTextSubtitles,
    externalSubtitles: externalSubtitles ?? this.externalSubtitles,
    externalSubtitlesWithoutReload:
        externalSubtitlesWithoutReload ?? this.externalSubtitlesWithoutReload,
    subtitleStyleFields: subtitleStyleFields ?? this.subtitleStyleFields,
    assStyleOverride: assStyleOverride ?? this.assStyleOverride,
    subtitleDelay: subtitleDelay ?? this.subtitleDelay,
    embeddedSubtitleDelay: embeddedSubtitleDelay ?? this.embeddedSubtitleDelay,
    subtitleEncoding: subtitleEncoding ?? this.subtitleEncoding,
    secondarySubtitles: secondarySubtitles ?? this.secondarySubtitles,
    pip: pip ?? this.pip,
    backgroundAudio: backgroundAudio ?? this.backgroundAudio,
    mediaSession: mediaSession ?? this.mediaSession,
    stats: stats ?? this.stats,
    controlsDrawnByEngine: controlsDrawnByEngine ?? this.controlsDrawnByEngine,
    ownsWindow: ownsWindow ?? this.ownsWindow,
  );

  @override
  List<Object?> get fields => [
    name,
    hls,
    dash,
    dashLive,
    dashMultiPeriod,
    clearKey,
    clearKeyMultiKey,
    widevine,
    headers,
    videoInterceptor,
    dnsOverHttps,
    serverCookies,
    authorizationStays,
    byteBudget,
    backBuffer,
    diskCache,
    adaptiveBitrate,
    videoSelection,
    preload,
    keepsPicture,
    seekPreviews,
    scrubbing,
    frameStep,
    liveEdgeSeek,
    dvrWindow,
    minRate,
    maxRate,
    maxVolume,
    audioDelay,
    audioDelayMost,
    audioPassthrough,
    audioCompressor,
    decoderModes,
    tunneling,
    frameRateMatching,
    toneMapping,
    deinterlace,
    hdrOutput,
    videoFits,
    videoTransform,
    rendersTextSubtitles,
    externalSubtitles,
    externalSubtitlesWithoutReload,
    subtitleStyleFields,
    assStyleOverride,
    subtitleDelay,
    embeddedSubtitleDelay,
    subtitleEncoding,
    secondarySubtitles,
    pip,
    backgroundAudio,
    mediaSession,
    stats,
    controlsDrawnByEngine,
    ownsWindow,
  ];
}
