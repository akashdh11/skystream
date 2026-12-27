// Plan 2J's final review, M4: the one reading of a system's name, which a
// search section's line, a sources group's header and the extension pages
// say. Each system's name is its own brand, the same in every language.
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show ExtensionSystem;
import 'package:skystream/common/l10n/extension_system_name.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

void main() {
  test("each system's name, in en, hi and kn", () {
    for (final locale in const [Locale('en'), Locale('hi'), Locale('kn')]) {
      final l10n = lookupAppLocalizations(locale);
      expect(
        {
          for (final system in ExtensionSystem.values)
            system: extensionSystemName(l10n, system),
        },
        {
          ExtensionSystem.skystream: 'SkyStream',
          ExtensionSystem.cloudstream: 'CloudStream',
          ExtensionSystem.nuvio: 'Nuvio',
          ExtensionSystem.stremio: 'Stremio',
        },
        reason: '$locale',
      );
    }
  });

  test('beside a provider it is left out where it would only say its name '
      'again, case and spaces aside', () {
    final l10n = lookupAppLocalizations(const Locale('en'));
    for (final (system, name, beside) in const [
      (ExtensionSystem.nuvio, 'Nuvio', null),
      (ExtensionSystem.skystream, ' sky Stream', null),
      (ExtensionSystem.skystream, 'Nuvio', 'SkyStream'),
      (ExtensionSystem.cloudstream, 'CloudStream Movies', 'CloudStream'),
      (ExtensionSystem.stremio, 'Cinemeta', 'Stremio'),
    ]) {
      expect(
        extensionSystemNameBeside(l10n, system, name),
        beside,
        reason: '$name of $system',
      );
    }
  });
}
