import 'package:sky_net/sky_net.dart' show DohProvider;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import '../../settings/settings.dart' show PlayerSettings, SubtitleOutline;
import '../domain/subtitle_style.dart'
    show
        engineSubtitleOffset,
        engineSubtitleScale,
        subtitleFontFamily,
        subtitleOutlineWidth;
import 'engine_choices.dart' show EngineChoices;

/// The engine-wide options the viewer's [choices] ask for, held to what the
/// engine has. [dohUrl] is the DNS-over-HTTPS service, if one is on, and
/// [seekPreviews] whether the seek bar shows pictures on this device.
///
/// A service that is known goes along with its addresses: the engine finds it
/// where the system's DNS keeps its name back, as the app does.
EngineOptions engineOptionsFrom(
  EngineChoices choices,
  EngineCapabilities capabilities, {
  Uri? dohUrl,
  bool seekPreviews = false,
}) {
  final service = capabilities.dnsOverHttps ? dohUrl : null;
  return EngineOptions(
    decoderMode: capabilities.decoderModes.contains(choices.decoderMode)
        ? choices.decoderMode
        : DecoderMode.auto,
    passthrough: capabilities.audioPassthrough
        ? choices.passthrough
        : PassthroughMode.auto,
    toneMapping: capabilities.toneMapping
        ? choices.toneMapping
        : ToneMapping.auto,
    deinterlace: capabilities.deinterlace
        ? choices.deinterlace
        : DeinterlaceMode.auto,
    compressor: choices.nightMode && capabilities.audioCompressor
        ? const AudioCompressor()
        : null,
    dohUrl: service,
    dohAddresses: service == null
        ? const []
        : DohProvider.addressesOf(service.host),
    seekPreviews: seekPreviews && capabilities.seekPreviews,
  );
}

/// The viewer's subtitle settings as the port's style. With [overStyled] it is
/// also that of the subtitles that bring a look of their own.
SubtitleStyle engineSubtitleStyleFrom(
  PlayerSettings settings, {
  bool overStyled = false,
}) => SubtitleStyle(
  fontFamily: subtitleFontFamily(settings.subtitleFont),
  fontScale: engineSubtitleScale(settings),
  bold: settings.subtitleBold,
  textArgb: _argb(settings.subtitleColor, settings.subtitleTextOpacity),
  edge: settings.subtitleOutline == SubtitleOutline.none
      ? SubtitleEdge.none
      : SubtitleEdge.outline,
  edgeSize: subtitleOutlineWidth(settings.subtitleOutline),
  backgroundArgb: _argb(
    settings.subtitleBackgroundColor,
    settings.subtitleBackgroundOpacity,
  ),
  bottomOffsetFraction: engineSubtitleOffset(settings),
  assRendering: overStyled ? AssRendering.appStyle : AssRendering.fileStyle,
);

/// [rgb] at [opacity], whatever alpha it was stored with.
int _argb(int rgb, double opacity) =>
    ((opacity.clamp(0.0, 1.0) * 255).round() << 24) | (rgb & 0xFFFFFF);

/// The stored resize mode, which is a display string, as a fit.
VideoFit videoFitFromSetting(String mode) => switch (mode.toLowerCase()) {
  'zoom' => VideoFit.crop,
  'stretch' => VideoFit.stretch,
  _ => VideoFit.fit,
};
