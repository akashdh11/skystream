import 'package:skystream/common/extensions/title_service.dart';

/// The names that providers are asked for [title] by (plan 4D, 4D-R6), the
/// likeliest first: one or two, or none for a title without a name.
///
/// - A TMDB title: TMDB's, which is English, then the one it has where it was
///   made, when that is in Latin letters.
/// - An anime opened as its TMDB title: TMDB's, then the romaji one of its
///   entry, by which many know the season.
/// - An anime that isn't linked: its English one, then its romaji one, whatever
///   language the page shows it in.
/// - Any other title: its own.
///
/// A second one that says the same as the first is left out. Season marks and
/// release words are still in them.
List<String> askedNamesOf(LoadedTitle title) {
  final shown = title.item.title;
  final entry = title.facts?.entry;
  final original = title.facts?.originalTitle;
  final names = switch (title.origin) {
    AniListOrigin() => [
      entry?.english ?? entry?.romaji ?? entry?.native ?? shown,
      entry?.romaji,
    ],
    TmdbOrigin() when entry != null => [shown, entry.romaji],
    TmdbOrigin() => [
      shown,
      if (original != null && !_notLatin.hasMatch(original)) original,
    ],
    ProviderOrigin() || StremioOrigin() || SavedOrigin() => [shown],
  };
  final asked = <String>[];
  final said = <String>{};
  for (final name in names) {
    final clean = name?.trim() ?? '';
    if (clean.isNotEmpty && said.add(_plain(clean))) asked.add(clean);
  }
  return List.unmodifiable(asked);
}

/// A letter of another script than Latin.
final RegExp _notLatin = RegExp(r'(?!\p{Script=Latin})\p{L}', unicode: true);

/// All that is neither a letter nor a digit, in any script.
final RegExp _notWords = RegExp(r'[^\p{L}\p{M}\p{N}]+', unicode: true);

/// [name] by its words alone; whole when it has none.
String _plain(String name) {
  final words = name.replaceAll(_notWords, ' ').trim().toLowerCase();
  return words.isEmpty ? name : words;
}
