import 'package:sky_core/sky_core.dart' show ExtensionSystem;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// [system]'s name, as the plain screens say it (plan 2J): a search section's
/// tag and the caption of each row of Search's provider picker (plan 3G,
/// `search_picker.dart`), a sources group's header, and the row of a system's
/// switch on its page in Settings.
///
/// It is the one reading of a system's name, so a name changed here changes
/// on every one of those screens (the final review's M4).
String extensionSystemName(AppLocalizations l10n, ExtensionSystem system) =>
    switch (system) {
      ExtensionSystem.skystream => l10n.searchTagSkyStream,
      ExtensionSystem.cloudstream => l10n.cloudStream,
      ExtensionSystem.stremio => l10n.searchTagStremio,
      ExtensionSystem.nuvio => l10n.searchTagNuvio,
    };

/// [system]'s name beside one of its providers called [name], or null where it
/// would only say the name again, case and spaces aside: "Nuvio" has no "Nuvio"
/// after it in the heading of its section (plan 3I, decision 7).
String? extensionSystemNameBeside(
  AppLocalizations l10n,
  ExtensionSystem system,
  String name,
) {
  String bare(String name) => name.replaceAll(RegExp(r'\s'), '').toLowerCase();
  final said = extensionSystemName(l10n, system);
  return bare(said) == bare(name) ? null : said;
}
