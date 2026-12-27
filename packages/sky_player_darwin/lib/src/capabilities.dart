import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

/// What the engine can do as long as its native player hasn't said it: the
/// column "general" of the Swift core's table, for the build as it is planned.
const darwinGeneralCapabilities = EngineCapabilities(
  name: 'aether',
  hls: true,
  dash: true,
  dashLive: true,
  clearKey: true,
  clearKeyMultiKey: true,
  headers: HeaderSupport.all,
  serverCookies: true,
  // One gap, left on purpose: when a source's first HLS list stays where it is
  // and one of its variant lists is redirected to another server, AVPlayer still
  // sends that server `Authorization` for the parts the list names. The app's
  // proxy isn't the way out: AirPlay may not reach it.
  authorizationStays: true,
  backBuffer: true,
  diskCache: true,
  preload: true,
  keepsPicture: true,
  seekPreviews: true,
  liveEdgeSeek: true,
  dvrWindow: true,
  minRate: 0.25,
  maxRate: 2,
  audioDelay: true,
  audioDelayMost: Duration(seconds: 2),
  audioCompressor: true,
  decoderModes: {DecoderMode.auto, DecoderMode.swPlusHw},
  videoFits: {VideoFit.fit, VideoFit.crop, VideoFit.stretch},
  videoTransform: true,
  externalSubtitles: true,
  externalSubtitlesWithoutReload: true,
  assStyleOverride: true,
  subtitleDelay: true,
  embeddedSubtitleDelay: true,
  subtitleEncoding: true,
  secondarySubtitles: true,
  pip: true,
  backgroundAudio: true,
  mediaSession: true,
  stats: true,
);
