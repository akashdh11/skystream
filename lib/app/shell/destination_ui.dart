import 'package:flutter/widgets.dart' show IconData;
import 'package:nightfall/nightfall.dart' show NavChrome, NfIcons;
import 'package:sky_core/sky_core.dart' show AppDestination;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// How a destination looks in the navigation chrome: its glyph and its name.
///
/// `AppDestination` is the app's own vocabulary and holds no UI, so the glyphs
/// and the labels live here, with the shell that draws them. The glyphs are the
/// kit's catalogue's ([NfIcons]); the labels are the strings that name the tabs
/// elsewhere in the app, so a language that is set is spoken by the chrome too.
extension DestinationUi on AppDestination {
  /// The destination's line glyph.
  IconData get icon => switch (this) {
    AppDestination.home => NfIcons.home,
    AppDestination.search => NfIcons.search,
    AppDestination.explore => NfIcons.explore,
    AppDestination.library => NfIcons.library,
    AppDestination.settings => NfIcons.settings,
  };

  /// The glyph while the destination is the current one. The boards draw the
  /// same line glyph, in the accent, and the kit's catalogue has no filled
  /// variants, so it is [icon].
  IconData get selectedIcon => icon;

  /// The destination's name in the language of [l10n]: a tooltip where the
  /// chrome shows no text, the text of a labelled pill, and what a screen
  /// reader calls it.
  String label(AppLocalizations l10n) => switch (this) {
    AppDestination.home => l10n.home,
    AppDestination.search => l10n.search,
    AppDestination.explore => l10n.explore,
    AppDestination.library => l10n.library,
    AppDestination.settings => l10n.settings,
  };
}

const List<AppDestination> _tabs = [
  AppDestination.home,
  AppDestination.explore,
  AppDestination.library,
  AppDestination.settings,
];

/// The destinations [chrome] lists, in the order it lists them: from the start
/// edge to the end edge in a pill, and from top to bottom on the rail.
/// - **The phone pill** lists Home, Explore, Library and Settings. Search is
///   not in it: the pill has a Search button beside it.
/// - **A top pill** lists those four and then Search, which `NfTopPill` draws
///   after a hairline.
/// - **The TV rail** lists Search first, then the four.
///
/// A pill is drawn from the right in a right-to-left language; the chrome
/// mirrors the list, so it is the same for every language. The lists are
/// constants, and cannot be changed.
List<AppDestination> navOrder(NavChrome chrome) => switch (chrome) {
  NavChrome.bottomPill => _tabs,
  NavChrome.landscapeTopPill ||
  NavChrome.iconTopPill ||
  NavChrome.labelledTopPill => const [..._tabs, AppDestination.search],
  NavChrome.tvRail => const [AppDestination.search, ..._tabs],
};
