import 'package:nightfall/nightfall.dart' show NfIcons;
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:skystream/common/settings/settings.dart'
    show ChoiceRow, OnTv, PrefValue, SettingsOption;

/// Subtitles: whether those that come with a look of their own keep it.
///
/// It means something with an engine alone that can draw them either way
/// (`EngineCapabilities.assStyleOverride`).
final styledSubtitlesRow = ChoiceRow<bool>(
  id: 'subtitles.styled',
  icon: NfIcons.film,
  title: (l10n) => l10n.playerStyleStyled,
  value: styledSubtitlesMine,
  options: [
    SettingsOption(false, (l10n) => l10n.playerStyleAsMade),
    SettingsOption(true, (l10n) => l10n.playerStyleMine),
  ],
  onTv: OnTv.loop,
);

/// Whether they are shown in the person's look.
const styledSubtitlesMine = PrefValue(PrefKeys.playerStyledSubtitlesMine);
