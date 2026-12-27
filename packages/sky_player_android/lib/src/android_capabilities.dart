import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

/// What the Android engine can do on a phone, until the native player has told
/// what it can do on this device.
///
/// `Capabilities.kt` holds the same table. What depends on the device or on the
/// app is left out here: a yes that comes later is better than one that has to
/// be taken back.
const EngineCapabilities kAndroidInitialCapabilities = EngineCapabilities(
  name: 'media3',
  // delivery
  hls: true,
  dash: true,
  dashLive: true,
  dashMultiPeriod: true,
  clearKey: true,
  clearKeyMultiKey: true,
  widevine: true,
  headers: HeaderSupport.all,
  dnsOverHttps: true,
  serverCookies: true,
  authorizationStays: true,
  // buffering and transport
  byteBudget: true,
  backBuffer: true,
  diskCache: true,
  adaptiveBitrate: true,
  videoSelection: VideoSelection.pin,
  keepsPicture: true,
  scrubbing: true,
  liveEdgeSeek: true,
  dvrWindow: true,
  minRate: 0.25,
  maxRate: 4.0,
  // sound
  maxVolume: 2.0,
  audioPassthrough: true,
  audioCompressor: true,
  // picture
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
  hdrOutput: true,
  videoFits: {VideoFit.fit, VideoFit.crop, VideoFit.stretch},
  videoTransform: true,
  // subtitles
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
  subtitleDelay: true,
  embeddedSubtitleDelay: true,
  subtitleEncoding: true,
  // platform
  backgroundAudio: true,
  mediaSession: true,
  stats: true,
);
