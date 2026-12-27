/// The subtitle colours that Settings and the player's style page offer, and
/// the names of what a subtitle setting can be.
library;

import 'package:skystream/features/settings/presentation/player_settings_provider.dart'
    show SubtitleFont, SubtitleOutline;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The caption colours worth offering, in the order broadcast captioning has
/// used them for decades: white first, then the high-contrast pair that stays
/// legible over bright scenes.
///
/// Bare ARGB rather than a name-keyed map: the names are translated, and a
/// translated key is not a stable identity for a stored colour.
/// [subtitleColorLabel] is the one place that names them.
const List<int> kSubtitleTextColors = <int>[
  0xFFFFFFFF,
  0xFFFFEB3B,
  0xFF4DD0E1,
  0xFF81C784,
  0xFFE040FB,
  0xFFEF5350,
  0xFF000000,
];

/// Box colours. The *alpha* of the stored value is never used —
/// `subtitleStyleFrom` replaces it with `PlayerSettings.subtitleBackgroundOpacity`
/// — so these are opaque and the opacity slider owns transparency outright.
const List<int> kSubtitleBackgroundColors = <int>[
  0xFF000000,
  0xFF303030,
  0xFFFFFFFF,
];

/// Name of [argb] if it is one of the offered colours, otherwise its hex.
///
/// A value can be off-list: older installs stored whatever the deleted dialog
/// wrote, and a settings row that says nothing at all is worse than one that
/// says `#FF8800`.
String subtitleColorLabel(AppLocalizations l10n, int argb) => switch (argb) {
  0xFFFFFFFF => l10n.colorWhite,
  0xFFFFEB3B => l10n.colorYellow,
  0xFF4DD0E1 => l10n.colorCyan,
  0xFF81C784 => l10n.colorGreen,
  0xFFE040FB => l10n.colorMagenta,
  0xFFEF5350 => l10n.colorRed,
  0xFF000000 => l10n.colorBlack,
  0xFF303030 => l10n.colorDarkGrey,
  _ => '#${(argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}',
};

String subtitleOutlineLabel(AppLocalizations l10n, SubtitleOutline outline) =>
    switch (outline) {
      SubtitleOutline.none => l10n.subtitleOutlineNone,
      SubtitleOutline.thin => l10n.subtitleOutlineThin,
      SubtitleOutline.normal => l10n.subtitleOutlineNormal,
      SubtitleOutline.thick => l10n.subtitleOutlineThick,
    };

/// Bottom for no lift, and the lift as a share of the picture otherwise.
String subtitlePositionLabel(AppLocalizations l10n, double raise) {
  final percent = (raise * 100).round();
  return percent == 0
      ? l10n.subtitlePositionBottom
      : l10n.subtitlePositionRaised(percent);
}

String subtitleFontLabel(AppLocalizations l10n, SubtitleFont font) =>
    switch (font) {
      SubtitleFont.standard => l10n.subtitleFontDefault,
      SubtitleFont.serif => l10n.subtitleFontSerif,
      SubtitleFont.monospace => l10n.subtitleFontMonospace,
    };

String subtitleOpacityLabel(AppLocalizations l10n, double opacity) =>
    l10n.subtitlePercent((opacity * 100).round());

/// A code page by the languages it is for, which is how people know them;
/// its own name for one this build does not offer.
String subtitleEncodingLabel(AppLocalizations l10n, String encoding) =>
    switch (encoding) {
      '' => l10n.subtitleEncodingAuto,
      'Windows-1250' => l10n.subtitleEncodingCentralEuropean,
      'Windows-1251' => l10n.subtitleEncodingCyrillic,
      'Windows-1252' => l10n.subtitleEncodingWestern,
      'Windows-1253' => l10n.subtitleEncodingGreek,
      'Windows-1254' => l10n.subtitleEncodingTurkish,
      'Windows-1255' => l10n.subtitleEncodingHebrew,
      'Windows-1256' => l10n.subtitleEncodingArabic,
      'Windows-1257' => l10n.subtitleEncodingBaltic,
      'Windows-1258' => l10n.subtitleEncodingVietnamese,
      _ => encoding,
    };
