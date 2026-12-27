import 'package:nightfall/nightfall.dart' show NfIcons;
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:skystream/common/settings/settings.dart';

/// Accounts: whether friends on Discord see what is watched here.
///
/// Discord's own app has to run beside this one, which it does on computers
/// alone. It knows this app by an id, so a build without one, which is not
/// [available], has no such row.
SwitchRow discordStatusRow({required bool available}) => SwitchRow(
  id: 'accounts.discord-status',
  icon: NfIcons.chat,
  title: (l10n) => l10n.discordStatus,
  shownWhen: (scope) => available && onDesktop(scope),
  value: const PrefValue(PrefKeys.discordStatus),
  line: (l10n, _) => l10n.discordStatusLine,
);
