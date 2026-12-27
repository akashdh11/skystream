import 'package:flutter/foundation.dart' show immutable, listEquals;
import 'package:sky_extensions/sky_extensions.dart' show ShelfItem;
import 'package:skystream/common/extensions/adult_types.dart' show isAdultType;

/// What the rows of a repository's page, or of all that is installed, are
/// narrowed to: what is there, or one kind of titles; and one language.
@immutable
final class HubFilter {
  const HubFilter({this.isThere = false, this.kind, this.language});

  /// Everything.
  static const HubFilter none = HubFilter();

  /// Only what is installed, or on.
  final bool isThere;

  /// Only what brings this kind of titles ([hubKindOf]); null for any.
  final String? kind;

  /// Only what is in this language ([hubLanguageOf]); null for any.
  final String? language;

  bool get isNone => this == none;

  /// Whether [item] stays, which is installed or on when it [isIn].
  bool takes(ShelfItem item, {required bool isIn}) =>
      (!isThere || isIn) && takesWhat(item);

  /// Whether [item] is of the [kind] and in the [language], there or not.
  bool takesWhat(ShelfItem item) =>
      (kind == null || item.types.any((type) => hubKindOf(type) == kind)) &&
      (language == null ||
          item.languages.any((one) => hubLanguageOf(one) == language));

  HubFilter withLanguage(String? language) =>
      HubFilter(isThere: isThere, kind: kind, language: language);

  @override
  bool operator ==(Object other) =>
      other is HubFilter &&
      other.isThere == isThere &&
      other.kind == kind &&
      other.language == language;

  @override
  int get hashCode => Object.hash(isThere, kind, language);

  @override
  String toString() =>
      'HubFilter(${isThere ? 'there, ' : ''}kind $kind, language $language)';
}

/// The kinds and the languages that some extensions name, for the chips that
/// narrow them.
@immutable
final class HubFacets {
  const HubFacets({this.kinds = const [], this.languages = const []});

  /// Those of [items]. A kind that all of them bring narrows nothing, and
  /// neither does the only language there is. What is for adults has no chip.
  factory HubFacets.of(Iterable<ShelfItem> items) {
    final kinds = <String, ({String type, int count})>{};
    final languages = <String, int>{};
    var all = 0;
    for (final item in items) {
      all++;
      for (final (kind, type) in {
        for (final type in item.types)
          if (hubKindOf(type) case final kind? when !isAdultType(type))
            kind: type,
      }.entries.map((one) => (one.key, one.value))) {
        final before = kinds[kind];
        kinds[kind] = (
          type: before?.type ?? type,
          count: (before?.count ?? 0) + 1,
        );
      }
      for (final language in {
        for (final one in item.languages) ?hubLanguageOf(one),
      }) {
        languages[language] = (languages[language] ?? 0) + 1;
      }
    }
    final named =
        [
          for (final MapEntry(key: kind, value: one) in kinds.entries)
            if (one.count < all) (kind: kind, one: one),
        ]..sort((a, b) {
          final byCount = b.one.count.compareTo(a.one.count);
          return byCount != 0 ? byCount : a.kind.compareTo(b.kind);
        });
    return HubFacets(
      kinds: List.unmodifiable([
        for (final one in named.take(_mostKinds)) one.one.type,
      ]),
      languages: languages.length < 2
          ? const []
          : List.unmodifiable(languages.keys.toList()..sort()),
    );
  }

  /// How many kinds have a chip: some lists name thirty, most of them once.
  static const int _mostKinds = 8;

  /// Each as an extension names it, the one that most of them bring first.
  final List<String> kinds;

  /// Their codes, or their names ([hubLanguageOf]).
  final List<String> languages;

  @override
  bool operator ==(Object other) =>
      other is HubFacets &&
      listEquals(other.kinds, kinds) &&
      listEquals(other.languages, languages);

  @override
  int get hashCode => Object.hash(kinds.length, languages.length);

  @override
  String toString() => 'HubFacets($kinds, $languages)';
}

/// Which kind of titles [type] is, however an extension writes it: `movie`,
/// `series`, `live` or `anime`, and any other by its letters, "AsianDrama" and
/// "Asian Drama" as one; null for none. `tv` is series to every system but
/// Stremio, where it is channels ([tvIsLive]).
String? hubKindOf(String type, {bool tvIsLive = false}) =>
    switch (type.toLowerCase().replaceAll(_betweenWords, '')) {
      '' => null,
      'movie' || 'movies' => 'movie',
      'series' || 'tvseries' => 'series',
      'tv' => tvIsLive ? 'live' : 'series',
      final other => other,
    };

final RegExp _betweenWords = RegExp(r'[\s_-]+');

/// The language [said] as one word for all the ways to write it: `pt_BR` and
/// `pt-br`, `EN` and `en`; null for none.
String? hubLanguageOf(String said) {
  final language = said.trim().toLowerCase().replaceAll('_', '-');
  return language.isEmpty ? null : language;
}
