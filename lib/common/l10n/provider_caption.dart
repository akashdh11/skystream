import 'package:sky_core/sky_core.dart' show ExtensionSystem;
import 'package:skystream/common/l10n/extension_system_name.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The second line of a provider's row, in Home's picker and in Search's:
/// [system]'s name, and after it [pluginName], the plugin's where it says more
/// than the provider's own (`SearchableProvider.pluginName`), else
/// [repositoryName], which a SkyStream provider alone has: "CloudStream ·
/// Atlas", "SkyStream · Synthetic Repo". With neither it is the system's name
/// alone.
///
/// Nuvio's one row is called Nuvio itself, so its line says what is inside.
///
/// The plugin's and the repository's names are foreign text, so they stand
/// isolated: right to left they take their place after the system's name, and
/// turn nothing round them.
String providerCaption(
  AppLocalizations l10n,
  ExtensionSystem system, {
  String? pluginName,
  String? repositoryName,
}) {
  if (system == ExtensionSystem.nuvio) return l10n.settingsNuvioLine;
  final name = extensionSystemName(l10n, system);
  final from = pluginName ?? repositoryName;
  return from == null ? name : '$name · \u2068$from\u2069';
}
