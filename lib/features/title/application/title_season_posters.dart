import 'package:sky_core/sky_core.dart' show TitleTarget, TmdbTitle;
import 'package:skystream/common/extensions/title_facts.dart' show SeasonFacts;
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle;

/// What TMDB knows of each of [seasons], by its number, where the page of
/// [target] may show them by their posters, or null where it shows their names
/// alone (plan 4D, 4D-R10): only a TMDB series has them, and at least half of its
/// seasons need one.
///
/// It is known with the title's details, and is the same until they load again.
Map<int, SeasonFacts>? seasonPostersOf(
  TitleTarget target,
  LoadedTitle? title,
  List<int> seasons,
) {
  if (target is! TmdbTitle || seasons.isEmpty) return null;
  final known = {
    for (final season in title?.facts?.seasons ?? const <SeasonFacts>[])
      season.number: season,
  };
  final have = seasons.where((number) => posterOf(known[number]) != null);
  return 2 * have.length >= seasons.length ? known : null;
}

/// The address of [season]'s poster, or null for none.
String? posterOf(SeasonFacts? season) {
  final url = season?.posterUrl?.trim() ?? '';
  return url.isEmpty ? null : url;
}
