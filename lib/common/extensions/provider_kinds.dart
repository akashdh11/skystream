/// What kinds of titles a provider has (plan 3I, Task 3I-0), read from what
/// its plugin declares: a SkyStream plugin's manifest, a CloudStream
/// provider's types.
library;

import 'package:sky_core/sky_core.dart' show MultimediaContentType;
import 'package:sky_extensions/sky_extensions.dart' show cloudStreamContentType;

/// A kind of titles a provider can have.
enum ProviderKind {
  /// Films.
  movies,

  /// Shows.
  series,

  /// Anime.
  anime,

  /// Live channels.
  live,

  /// Something else: its plugin's word for it is none of the ones known.
  other,
}

/// The kinds of a provider that declares none, in either system: films. (v2
/// read such a CloudStream provider as `other`.)
const Set<ProviderKind> kUndeclaredKinds = {ProviderKind.movies};

/// The kinds a SkyStream plugin's [manifest] declares, which each of its
/// providers has: those of the first of `categories`, `tvTypes` and `types`
/// that holds a word, a list of them or one alone, as v2 read them
/// (`js_based_provider.dart:512-575`); else [kUndeclaredKinds].
///
/// The manifest is the plugin's own text, so any of them can hold anything:
/// what is no text, or is blank, is no word, and nothing throws. A word's
/// case and the spaces round it don't count.
Set<ProviderKind> skyStreamKindsOf(Map<String, Object?> manifest) {
  for (final key in const ['categories', 'tvTypes', 'types']) {
    final value = manifest[key];
    final words = [
      for (final word in value is List ? value : [value])
        if (word is String && word.trim().isNotEmpty) word.trim().toLowerCase(),
    ];
    if (words.isNotEmpty) return Set.unmodifiable(words.map(_kindOfWord));
  }
  return kUndeclaredKinds;
}

ProviderKind _kindOfWord(String word) => switch (word) {
  'movie' || 'movies' => ProviderKind.movies,
  'tv' ||
  'series' ||
  'tvseries' ||
  'tvshow' ||
  'tvshows' => ProviderKind.series,
  'anime' => ProviderKind.anime,
  'livetv' || 'iptv' || 'livestream' => ProviderKind.live,
  _ => ProviderKind.other,
};

/// The kinds of a CloudStream provider that says it has [types]
/// (`CloudStreamProviderInfo.types`), each read as the engine reads a title's
/// ([cloudStreamContentType]); [kUndeclaredKinds] for none.
Set<ProviderKind> cloudStreamKindsOf(List<String> types) =>
    types.isEmpty ? kUndeclaredKinds : Set.unmodifiable(types.map(_kindOfType));

ProviderKind _kindOfType(String type) => switch (cloudStreamContentType(type)) {
  MultimediaContentType.movie => ProviderKind.movies,
  MultimediaContentType.series => ProviderKind.series,
  MultimediaContentType.anime => ProviderKind.anime,
  MultimediaContentType.livestream => ProviderKind.live,
  MultimediaContentType.other => ProviderKind.other,
};
