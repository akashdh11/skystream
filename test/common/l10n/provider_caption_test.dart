// The second line of a provider's row, in Home's picker and in Search's: one
// rule for every system (the owner's feedback of 26 December, point 8).
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show ExtensionSystem;
import 'package:skystream/common/l10n/provider_caption.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

void main() {
  final l10n = lookupAppLocalizations(const Locale('en'));

  test("it is the system's name, then the plugin's, else the repository's, "
      'isolated; alone where there is neither', () {
    for (final (system, name) in [
      (ExtensionSystem.skystream, 'SkyStream'),
      (ExtensionSystem.cloudstream, 'CloudStream'),
      (ExtensionSystem.stremio, 'Stremio'),
    ]) {
      String said({String? plugin, String? repository}) => providerCaption(
        l10n,
        system,
        pluginName: plugin,
        repositoryName: repository,
      );
      expect(said(), name);
      expect(said(plugin: 'Atlas'), '$name · \u2068Atlas\u2069');
      expect(
        said(repository: 'Synthetic Repo'),
        '$name · \u2068Synthetic Repo\u2069',
      );
      expect(
        said(plugin: 'Atlas', repository: 'Synthetic Repo'),
        '$name · \u2068Atlas\u2069',
      );
    }
  });

  test("Nuvio's one row says what is inside, not its name again", () {
    expect(
      providerCaption(l10n, ExtensionSystem.nuvio),
      'Scrapers that find sources',
    );
  });
}
