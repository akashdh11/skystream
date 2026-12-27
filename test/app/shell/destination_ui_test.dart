// What the navigation chrome shows for each destination: the order each chrome
// lists them in, the glyphs, and the labels in the language that is set.
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NavChrome, NfIcons;
import 'package:sky_core/sky_core.dart' show AppDestination;
import 'package:skystream/app/shell/destination_ui.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

void main() {
  test('the orders: Search is the separate button of the phone pill, last in a '
      'top pill, and first on the rail', () {
    const others = [
      AppDestination.home,
      AppDestination.explore,
      AppDestination.library,
      AppDestination.settings,
    ];
    expect(navOrder(NavChrome.bottomPill), others);
    for (final chrome in [
      NavChrome.landscapeTopPill,
      NavChrome.iconTopPill,
      NavChrome.labelledTopPill,
    ]) {
      expect(navOrder(chrome), [...others, AppDestination.search]);
    }
    expect(navOrder(NavChrome.tvRail), [AppDestination.search, ...others]);
  });

  test('each destination has its own glyph, in the kit\'s catalogue, and draws '
      'the same line glyph when it is current', () {
    expect(
      {for (final d in AppDestination.values) d: d.icon},
      {
        AppDestination.home: NfIcons.home,
        AppDestination.search: NfIcons.search,
        AppDestination.explore: NfIcons.explore,
        AppDestination.library: NfIcons.library,
        AppDestination.settings: NfIcons.settings,
      },
    );
    for (final d in AppDestination.values) {
      expect(d.selectedIcon, d.icon, reason: d.name);
    }
  });

  test('the labels are the app\'s strings for the tabs, in the language asked '
      'for', () {
    for (final locale in const [Locale('en'), Locale('hi'), Locale('kn')]) {
      final l10n = lookupAppLocalizations(locale);
      expect(
        {for (final d in AppDestination.values) d: d.label(l10n)},
        {
          AppDestination.home: l10n.home,
          AppDestination.search: l10n.search,
          AppDestination.explore: l10n.explore,
          AppDestination.library: l10n.library,
          AppDestination.settings: l10n.settings,
        },
        reason: locale.languageCode,
      );
    }
  });
}
