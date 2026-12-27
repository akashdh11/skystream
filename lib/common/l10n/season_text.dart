import 'package:sky_core/sky_core.dart' show SeasonName;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// What season [number] of a title is called: "Season 2: The Ridge", the name
/// alone where that says as much ("Season 2", "Specials"), or "Season 2" where
/// it has none.
///
/// [sent] are the names its provider sent, which may count its seasons otherwise
/// ([SeasonName.displaySeason]): one that sent a name and no number of its own
/// means the name alone.
///
/// The title's page has the same rule in a copy of its own (`seasonTextsOf`),
/// which knows TMDB's names too.
String seasonTextOf(
  int number,
  AppLocalizations l10n, {
  Iterable<SeasonName> sent = const [],
}) {
  final own = sent.where((season) => season.season == number).lastOrNull;
  final name = own?.name?.trim() ?? '';
  final given = own?.displaySeason;
  final shown = given ?? number;
  final plain = shown == 0 ? l10n.seasonSpecials : l10n.seasonWithNumber(shown);
  // What English calls a season that has no name of its own.
  final isPlain = switch (name.toLowerCase()) {
    '' => true,
    'specials' => shown == 0,
    final it => it == 'season $shown',
  };
  if (isPlain) return plain;
  final saysAll =
      shown == 0 ||
      given == null ||
      RegExp('(?<![0-9])0*$shown(?![0-9])').hasMatch(name);
  return saysAll ? name : l10n.seasonNumberAndName(shown, name);
}
