import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

/// What the engine can do. [multiKey]: whether FFmpeg takes a key for each track
/// ([hasMultiKey]). [opensAhead]: whether mpv can get a second film ready, which
/// ours can. [hasScreen]: whether it has a window that the app draws in. Where it
/// has one, there are the system's media controls as well.
EngineCapabilities mpvCapabilities({
  required bool multiKey,
  required bool opensAhead,
  required bool hasScreen,
}) => EngineCapabilities(
  name: 'mpv',
  hls: true,
  dash: true,
  dashLive: true,
  clearKey: true,
  clearKeyMultiKey: multiKey,
  headers: HeaderSupport.all,
  // serverCookies and authorizationStays: each part is a request of its own to
  // mpv, which has forgotten where the playlist came from and what came with it.
  preload: opensAhead,
  keepsPicture: true,
  byteBudget: true,
  backBuffer: true,
  adaptiveBitrate: true,
  videoSelection: VideoSelection.pin,
  scrubbing: true,
  frameStep: true,
  liveEdgeSeek: true,
  dvrWindow: true,
  minRate: 0.25,
  maxRate: 4,
  maxVolume: 2,
  audioDelay: true,
  audioCompressor: true,
  decoderModes: const {
    DecoderMode.auto,
    DecoderMode.hwPlusSw,
    DecoderMode.swPlusHw,
  },
  toneMapping: true,
  deinterlace: true,
  hdrOutput: true,
  videoFits: VideoFit.values.toSet(),
  videoTransform: true,
  rendersTextSubtitles: true,
  externalSubtitles: true,
  externalSubtitlesWithoutReload: true,
  assStyleOverride: true,
  subtitleDelay: true,
  embeddedSubtitleDelay: true,
  subtitleEncoding: true,
  secondarySubtitles: true,
  subtitleStyleFields: const {
    SubtitleStyleField.fontFamily,
    SubtitleStyleField.fontScale,
    SubtitleStyleField.bold,
    SubtitleStyleField.italic,
    SubtitleStyleField.textColor,
    SubtitleStyleField.edge,
    SubtitleStyleField.edgeColor,
    SubtitleStyleField.edgeSize,
    SubtitleStyleField.background,
    SubtitleStyleField.alignment,
    SubtitleStyleField.bottomOffset,
  },
  stats: true,
  ownsWindow: hasScreen,
  controlsDrawnByEngine: hasScreen,
  mediaSession: hasScreen,
);

/// Whether the FFmpeg that calls itself [version] takes a key for each track. It
/// learned that with 8.1. A version that isn't a number is a newer one: a build
/// from its sources, such as `N-128420-g1a2b3c`.
bool hasMultiKey(String version) {
  final release = RegExp(r'^n?(\d+)\.(\d+)').firstMatch(version);
  if (release == null) return true;
  final [major, minor] = [
    for (final group in [1, 2]) int.parse(release[group]!),
  ];
  return major > 8 || major == 8 && minor >= 1;
}
