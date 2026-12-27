import 'package:meta/meta.dart';

import '../diagnostics/redaction.dart' show redactAddresses;

/// What a grid page shows: a whole list, as a View all or a catalog opens it
/// (Ruling 3B-2).
///
/// A target travels in the page's location, as its query ([toQuery], and
/// [fromQuery] back), so a restored page finds its grid again. The keys are
/// readable and stay the same across versions:
///
/// | Kind | Keys (`?` optional) |
/// |---|---|
/// | [ProviderSectionGrid] | `kind=section`, `provider` (the Home-providers view's id), `section`, `name?` |
/// | [SearchSectionGrid] | `kind=search`, `q` (the query as given: Search's trimmed query, as its producer passes it), `section` (a search section's id, never an address), `name?` |
/// | [TmdbListGrid] | `kind=tmdb`, `list` (a TMDB list's name, as `popularMovies`), `genre?` (a TMDB genre's id, in decimal), `year?`, `minRating?`, `language?` (an Explore language's tag, as `kn-IN`), `name?` |
/// | [AniListSectionGrid] | `kind=anilist`, `section` (an Anime section's name, as `trending`), `genre?` (an AniList genre's name), `year?`, `minScore?`, `titleLanguage?` (a title language's name, as `romaji`), `name?` |
/// | [ForYouGrid] | `kind=for-you` |
/// | [StremioCatalogGrid] | `kind=catalog`, `addon` (the add-on's ref, 16 lowercase hex characters), `type`, `id`, `genre?` (one of the catalog's own), `name?` |
///
/// An optional that is blank (empty, or only spaces) is left out, written or
/// read. A number is written as Dart writes it, and read back with
/// `int.tryParse`, a `year` or a `minScore`, or `double.tryParse`, a
/// `minRating`, which must be finite.
///
/// [ExploreSearchGrid] alone has no location, so it isn't in the table: its
/// query is empty, and names no grid.
///
/// A target carries no art, no headers and no add-on address (OV3 §4.4,
/// rule 2): any of them can hold a key, and a location is logged and saved.
/// So the [name] is what the header has before the grid's data loads.
///
/// Two targets are equal when they are of one kind and every field is equal.
/// [toString] is safe to log: every address in it is cut to its host.
@immutable
sealed class GridTarget {
  const GridTarget();

  /// The grid's name, as the screen that opened it showed it, or null when it
  /// gave none: what the page's header has before the grid's data loads.
  String? get name;

  /// The target as a location's query: the table's keys, with each blank
  /// optional left out. Empty for the one kind with no location
  /// ([ExploreSearchGrid]).
  Map<String, String> toQuery();

  /// The target that [query] names, or null when it names none.
  ///
  /// It refuses a missing or unknown `kind`, and a missing or blank key its
  /// kind needs: `provider` or `section` for a provider section, `q` or
  /// `section` for a search section, `list` for a TMDB list, `section` for
  /// an AniList section, `addon`, `type` or `id` for an add-on's catalog. It
  /// refuses a given `year` or `minScore` that isn't a whole number, and a
  /// given `minRating` that isn't a finite number (plan 3F, Ruling 3F-3), and
  /// an `addon` that isn't a ref. It ignores a blank optional, and every key
  /// that is not the kind's.
  static GridTarget? fromQuery(Map<String, String> query) =>
      switch (query['kind']) {
        _sectionKind => ProviderSectionGrid._fromQuery(query),
        _searchKind => SearchSectionGrid._fromQuery(query),
        _tmdbKind => TmdbListGrid._fromQuery(query),
        _aniListKind => AniListSectionGrid._fromQuery(query),
        _catalogKind => StremioCatalogGrid._fromQuery(query),
        _forYouKind => const ForYouGrid(),
        _ => null,
      };
}

/// A section of a provider's feed, all of it: what the section's View all
/// opens.
///
/// [provider] and [section] are opaque here: never parsed, only handed back
/// to the grid's source.
final class ProviderSectionGrid extends GridTarget {
  const ProviderSectionGrid(this.provider, this.section, {this.name});

  /// The provider whose feed holds the section: the Home-providers view's
  /// id.
  final String provider;

  /// The section's key within [provider]'s feed.
  final String section;

  @override
  final String? name;

  static ProviderSectionGrid? _fromQuery(Map<String, String> query) {
    final provider = _given(query['provider']);
    final section = _given(query['section']);
    if (provider == null || section == null) return null;
    return ProviderSectionGrid(provider, section, name: _given(query['name']));
  }

  @override
  Map<String, String> toQuery() => {
    'kind': _sectionKind,
    'provider': provider,
    'section': section,
    'name': ?_given(name),
  };

  @override
  bool operator ==(Object other) =>
      other is ProviderSectionGrid &&
      other.provider == provider &&
      other.section == section &&
      other.name == name;

  @override
  int get hashCode => Object.hash(ProviderSectionGrid, provider, section, name);

  /// Every address cut to its host: a target holds none of an add-on's, but
  /// the ids and the name are the provider's to choose.
  @override
  String toString() => redactAddresses(
    'ProviderSectionGrid($provider, $section'
    '${name == null ? '' : ', name: $name'})',
  );
}

/// One search section of a query, all of it: what the section's View all
/// opens on Search (plan 3G, Ruling 3G-11).
///
/// [query] is the query the section's results are of, and the location's
/// `q`. Its producer passes Search's query as the holder ran it, trimmed, as
/// the history holds it: that is the caller's contract, and nothing here
/// trims. [section] is the section's id in the searchable-providers view,
/// opaque here: a Stremio add-on's is its ref, never its address. Both are
/// kept as given and handed back to the grid's source, so
/// `fromQuery(toQuery())` gives back an equal target.
final class SearchSectionGrid extends GridTarget {
  const SearchSectionGrid(this.query, this.section, {this.name});

  /// The query, as given: the holder's trimmed query, as its producer
  /// passes it. It is kept as it is, and `q` is read back as written.
  final String query;

  /// The section's id: its entry's in the searchable-providers view.
  final String section;

  @override
  final String? name;

  static SearchSectionGrid? _fromQuery(Map<String, String> query) {
    final q = _given(query['q']);
    final section = _given(query['section']);
    if (q == null || section == null) return null;
    return SearchSectionGrid(q, section, name: _given(query['name']));
  }

  @override
  Map<String, String> toQuery() => {
    'kind': _searchKind,
    'q': query,
    'section': section,
    'name': ?_given(name),
  };

  @override
  bool operator ==(Object other) =>
      other is SearchSectionGrid &&
      other.query == query &&
      other.section == section &&
      other.name == name;

  @override
  int get hashCode => Object.hash(SearchSectionGrid, query, section, name);

  /// Its section and its query's length, never the query, which is the
  /// person's text (Ruling 3G-22); every address cut to its host, as a
  /// section's id is the provider's to choose.
  @override
  String toString() => redactAddresses(
    'SearchSectionGrid(section: $section, ${query.length} characters)',
  );
}

/// A TMDB list, all of it, with the filters Explore's TMDB mode had when its
/// row's View all opened it (plan 3F, Ruling 3F-3).
///
/// [list] names one of sky_data's TMDB lists by its name, and is opaque
/// here: the grid's source reads it, and a name no list has gives a grid that
/// can't be shown. A list's name fixes its kind, films or series, so no
/// `type` travels. Each filter is off while null.
final class TmdbListGrid extends GridTarget {
  const TmdbListGrid(
    this.list, {
    this.genre,
    this.year,
    this.minRating,
    this.language,
    this.name,
  });

  /// The list's name, as `popularMovies`.
  final String list;

  /// A TMDB genre's id, in decimal, as `28`: kept as the location carries
  /// it, and read by the grid's source.
  final String? genre;

  /// The year of release, or of first airing.
  final int? year;

  /// The least vote average, out of 10.
  final double? minRating;

  /// The Explore language's tag, as `kn-IN`, whose titles' own language the
  /// list is filtered by.
  final String? language;

  @override
  final String? name;

  static TmdbListGrid? _fromQuery(Map<String, String> query) {
    final list = _given(query['list']);
    final year = _wholeOf(query['year']);
    final minRating = _finiteOf(query['minRating']);
    if (list == null || year == null || minRating == null) return null;
    return TmdbListGrid(
      list,
      genre: _given(query['genre']),
      year: year.value,
      minRating: minRating.value,
      language: _given(query['language']),
      name: _given(query['name']),
    );
  }

  @override
  Map<String, String> toQuery() => {
    'kind': _tmdbKind,
    'list': list,
    'genre': ?_given(genre),
    'year': ?year?.toString(),
    'minRating': ?minRating?.toString(),
    'language': ?_given(language),
    'name': ?_given(name),
  };

  @override
  bool operator ==(Object other) =>
      other is TmdbListGrid &&
      other.list == list &&
      other.genre == genre &&
      other.year == year &&
      other.minRating == minRating &&
      other.language == language &&
      other.name == name;

  @override
  int get hashCode =>
      Object.hash(TmdbListGrid, list, genre, year, minRating, language, name);

  /// Every address cut to its host: a link gives the list, the genre, the
  /// language and the name as it likes.
  @override
  String toString() => redactAddresses(
    'TmdbListGrid($list'
    '${genre == null ? '' : ', genre: $genre'}'
    '${year == null ? '' : ', year: $year'}'
    '${minRating == null ? '' : ', minRating: $minRating'}'
    '${language == null ? '' : ', language: $language'}'
    '${name == null ? '' : ', name: $name'})',
  );
}

/// An AniList section, all of it, with the filters Explore's Anime mode had
/// when its row's View all opened it, and the language its titles were
/// shown in (plan 3F, Ruling 3F-3).
///
/// [section] names one of sky_data's Anime sections by its name, and is
/// opaque here: the grid's source reads it, and a name no section has gives
/// a grid that can't be shown. Each filter is off while null.
final class AniListSectionGrid extends GridTarget {
  const AniListSectionGrid(
    this.section, {
    this.genre,
    this.year,
    this.minScore,
    this.titleLanguage,
    this.name,
  });

  /// The section's name, as `trending`.
  final String section;

  /// An AniList genre by AniList's own name, as `Action`.
  final String? genre;

  /// A year of airing.
  final int? year;

  /// The score, out of 100, that a title's average must be above.
  final int? minScore;

  /// The name of the language the titles are shown in, as `romaji`: English
  /// while null.
  final String? titleLanguage;

  @override
  final String? name;

  static AniListSectionGrid? _fromQuery(Map<String, String> query) {
    final section = _given(query['section']);
    final year = _wholeOf(query['year']);
    final minScore = _wholeOf(query['minScore']);
    if (section == null || year == null || minScore == null) return null;
    return AniListSectionGrid(
      section,
      genre: _given(query['genre']),
      year: year.value,
      minScore: minScore.value,
      titleLanguage: _given(query['titleLanguage']),
      name: _given(query['name']),
    );
  }

  @override
  Map<String, String> toQuery() => {
    'kind': _aniListKind,
    'section': section,
    'genre': ?_given(genre),
    'year': ?year?.toString(),
    'minScore': ?minScore?.toString(),
    'titleLanguage': ?_given(titleLanguage),
    'name': ?_given(name),
  };

  @override
  bool operator ==(Object other) =>
      other is AniListSectionGrid &&
      other.section == section &&
      other.genre == genre &&
      other.year == year &&
      other.minScore == minScore &&
      other.titleLanguage == titleLanguage &&
      other.name == name;

  @override
  int get hashCode => Object.hash(
    AniListSectionGrid,
    section,
    genre,
    year,
    minScore,
    titleLanguage,
    name,
  );

  /// Every address cut to its host: a link gives the section, the genre, the
  /// title language and the name as it likes.
  @override
  String toString() => redactAddresses(
    'AniListSectionGrid($section'
    '${genre == null ? '' : ', genre: $genre'}'
    '${year == null ? '' : ', year: $year'}'
    '${minScore == null ? '' : ', minScore: $minScore'}'
    '${titleLanguage == null ? '' : ', titleLanguage: $titleLanguage'}'
    '${name == null ? '' : ', name: $name'})',
  );
}

/// One catalog of a Stremio add-on, all of it: what its row's View all opens
/// in Explore (plan 3S, Task 3S-9).
///
/// It never carries the add-on's address, which can hold the person's key:
/// [addonRef] names the add-on as a `StremioTitle`'s does, and the grid's
/// source finds it among the add-ons that are on. [type] and [id] are the
/// add-on's own words for the catalog, opaque here.
final class StremioCatalogGrid extends GridTarget {
  const StremioCatalogGrid(
    this.addonRef,
    this.type,
    this.id, {
    this.genre,
    this.name,
  });

  /// The add-on's ref: 16 lowercase hex characters. A location holds nothing
  /// else in its place, an add-on's address least of all: without a ref it
  /// names no grid.
  final String addonRef;

  /// The catalog's type, such as `movie`.
  final String type;

  /// The catalog's id, such as `top`.
  final String id;

  /// The genre the grid opens under, one of the catalog's own, or null for
  /// all of it.
  final String? genre;

  /// The catalog's title as its row showed it, such as "Popular · Movies",
  /// without the add-on's name.
  @override
  final String? name;

  static StremioCatalogGrid? _fromQuery(Map<String, String> query) {
    final addon = _refOf(query['addon']);
    final type = _given(query['type']);
    final id = _given(query['id']);
    if (addon == null || type == null || id == null) return null;
    return StremioCatalogGrid(
      addon,
      type,
      id,
      genre: _given(query['genre']),
      name: _given(query['name']),
    );
  }

  @override
  Map<String, String> toQuery() => {
    'kind': _catalogKind,
    'addon': ?_refOf(addonRef),
    'type': type,
    'id': id,
    'genre': ?_given(genre),
    'name': ?_given(name),
  };

  @override
  bool operator ==(Object other) =>
      other is StremioCatalogGrid &&
      other.addonRef == addonRef &&
      other.type == type &&
      other.id == id &&
      other.genre == genre &&
      other.name == name;

  @override
  int get hashCode =>
      Object.hash(StremioCatalogGrid, addonRef, type, id, genre, name);

  /// Every address cut to its host: the target holds none of the add-on's,
  /// but the type, the id, the genre and the name are its to choose.
  @override
  String toString() => redactAddresses(
    'StremioCatalogGrid($addonRef, $type, $id'
    '${genre == null ? '' : ', genre: $genre'}'
    '${name == null ? '' : ', name: $name'})',
  );
}

/// All that the open profile is suggested, as Home's row "For you" opens it.
final class ForYouGrid extends GridTarget {
  const ForYouGrid();

  /// None: its source names it, in the app's language.
  @override
  String? get name => null;

  @override
  Map<String, String> toQuery() => const {'kind': _forYouKind};

  @override
  bool operator ==(Object other) => other is ForYouGrid;

  @override
  int get hashCode => (ForYouGrid).hashCode;

  @override
  String toString() => 'ForYouGrid()';
}

/// The byte-order mark, U+FEFF.
const int _byteOrderMark = 0xFEFF;

/// [name] with every leading U+FEFF taken off, and nothing else: a section's
/// name as a location carries it (plan 3E, Rulings 3E-36 M4 and 3E-47(b)).
///
/// Dart's UTF-8 decoder takes a leading U+FEFF as a byte-order mark, so a
/// location drops one: a [ProviderSectionGrid] whose section starts with one
/// comes back from its location without it. A name a provider wrote with
/// several would keep the rest through a location, so every one is taken off
/// here. It is the one rule by which Home's View all names the section it
/// opens, so the page restored from its location names the same one, and its
/// seed is found under that target (Ruling 3E-16, M6); and by which Home's
/// sources and SkyStream's worker match a section's name to a key, both sides
/// taken so (Ruling 3E-17). A mark that doesn't lead is the name's, and
/// stays.
String sectionNameOf(String name) {
  var start = 0;
  while (start < name.length && name.codeUnitAt(start) == _byteOrderMark) {
    start++;
  }
  return name.substring(start);
}

/// The `kind` of each target.
const String _sectionKind = 'section';
const String _searchKind = 'search';
const String _tmdbKind = 'tmdb';
const String _aniListKind = 'anilist';
const String _catalogKind = 'catalog';
const String _forYouKind = 'for-you';

/// An add-on's ref: 16 lowercase hex characters.
final RegExp _refPattern = RegExp(r'^[0-9a-f]{16}$');

/// [value], or null when it is no add-on's ref, as `TitleTarget` reads one.
String? _refOf(String? value) =>
    value != null && _refPattern.hasMatch(value) ? value : null;

/// [value] as it is, or null when it is missing, empty or only spaces, as
/// `TitleTarget` reads one.
String? _given(String? value) =>
    value == null || value.trim().isEmpty ? null : value;

/// An optional number as a query gives it (Ruling 3F-3): its `value`, null
/// while it is missing or blank.
typedef _Number<T extends num> = ({T? value});

/// [value] as a whole number, as `int.tryParse` reads one: a record whose
/// value is null while [value] is missing or blank, or null when it is given
/// and is no whole number.
_Number<int>? _wholeOf(String? value) {
  final given = _given(value);
  if (given == null) return (value: null);
  final whole = int.tryParse(given);
  return whole == null ? null : (value: whole);
}

/// [value] as a finite number, as `double.tryParse` reads one: a record whose
/// value is null while [value] is missing or blank, or null when it is given
/// and is no number, or not a finite one, as `NaN` or `Infinity`.
_Number<double>? _finiteOf(String? value) {
  final given = _given(value);
  if (given == null) return (value: null);
  final number = double.tryParse(given);
  return number == null || !number.isFinite ? null : (value: number);
}

/// What Explore's search found for [query] in one of Explore's sources (plan
/// 3S, Task 3S-11).
///
/// It never travels. The search's page shows its grid itself and keeps the
/// target in memory, under its own route: the query is the person's text, and
/// a location is logged and saved. So [toQuery] is empty, which names no grid
/// ([GridTarget.fromQuery]), and `AppNavigator.openGrid` opens nothing for it.
///
/// [source] is the name of Explore's source, opaque here. [query] is what the
/// person submitted, trimmed: its producer's to trim, and nothing here does.
final class ExploreSearchGrid extends GridTarget {
  const ExploreSearchGrid(this.source, this.query);

  /// The name of the source that is searched.
  final String source;

  /// The words searched for, as given.
  final String query;

  /// None: the page's own field says what the grid is of.
  @override
  String? get name => null;

  @override
  Map<String, String> toQuery() => const {};

  @override
  bool operator ==(Object other) =>
      other is ExploreSearchGrid &&
      other.source == source &&
      other.query == query;

  @override
  int get hashCode => Object.hash(ExploreSearchGrid, source, query);

  /// Its source and its query's length, never the query, as
  /// [SearchSectionGrid]'s.
  @override
  String toString() => redactAddresses(
    'ExploreSearchGrid(source: $source, ${query.length} characters)',
  );
}
