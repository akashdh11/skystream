/// What Explore's feed holds (plan 3F, Ruling 3F-12): its state's values, told
/// apart by type, which `explore_feed.dart` makes and gives on.
library;

import 'package:flutter/foundation.dart' show immutable, listEquals;
import 'package:sky_data/sky_data.dart'
    show AniListMedia, AniListTitleLanguage, TmdbListItem;
import 'package:skystream/common/extensions/failure_reason.dart'
    show FailureReason;
import 'package:skystream/common/metadata/explore_words.dart';

/// What Explore's feed holds (Ruling 3F-12): both modes live, or dropped at
/// a critical memory warning to their filters alone.
@immutable
sealed class ExploreFeedState {
  const ExploreFeedState();
}

/// Both modes as they show: the mode chosen, the Explore language, the title
/// language AniList's titles are shown in, and each mode's feed.
///
/// Equal by every field. Its [toString] names states and counts, never an
/// address.
final class ExploreFeedLive extends ExploreFeedState {
  const ExploreFeedLive({
    required this.mode,
    required this.language,
    required this.titleLanguage,
    required this.tmdb,
    required this.anime,
  });

  /// The mode shown, kept in `PrefKeys.exploreMode`.
  final ExploreMode mode;

  /// The Explore language's tag, one of [kExploreLanguages], kept in
  /// `PrefKeys.exploreLanguage`: TMDB's titles are filtered by it.
  final String language;

  /// The language AniList's titles are shown in, kept in
  /// `PrefKeys.exploreAnimeTitleLanguage`.
  final AniListTitleLanguage titleLanguage;

  /// TMDB mode's feed: eight rows.
  final ExploreModeFeed tmdb;

  /// Anime mode's feed: six rows.
  final ExploreModeFeed anime;

  /// The feed of [mode]: for Stremio's, whose titles are `ExploreCatalogs`',
  /// one with no row and no filter.
  ExploreModeFeed feedOf(ExploreMode mode) => switch (mode) {
    ExploreMode.tmdb => tmdb,
    ExploreMode.anime => anime,
    ExploreMode.stremio => _none,
  };

  static const _none = ExploreModeFeed(
    filters: ExploreFilters(),
    generation: 0,
    key: ExploreKeyState.usable,
    hero: ExploreHeroIdle(),
    rows: [],
  );

  @override
  bool operator ==(Object other) =>
      other is ExploreFeedLive &&
      other.mode == mode &&
      other.language == language &&
      other.titleLanguage == titleLanguage &&
      other.tmdb == tmdb &&
      other.anime == anime;

  @override
  int get hashCode => Object.hash(mode, language, titleLanguage, tmdb, anime);

  @override
  String toString() =>
      'ExploreFeedLive(${mode.name}, language: $language, titles in '
      '${titleLanguage.name}; tmdb: $tmdb; anime: $anime)';
}

/// The drop's own state (Ruling 3F-12), which the build never returns: each
/// mode's filters alone, which the next build keeps.
///
/// Equal by its filters.
final class ExploreFeedDropped extends ExploreFeedState {
  const ExploreFeedDropped({
    required this.tmdbFilters,
    required this.animeFilters,
  });

  /// TMDB mode's filters.
  final ExploreFilters tmdbFilters;

  /// Anime mode's filters.
  final ExploreFilters animeFilters;

  @override
  bool operator ==(Object other) =>
      other is ExploreFeedDropped &&
      other.tmdbFilters == tmdbFilters &&
      other.animeFilters == animeFilters;

  @override
  int get hashCode => Object.hash(tmdbFilters, animeFilters);

  @override
  String toString() =>
      'ExploreFeedDropped(tmdb: $tmdbFilters; anime: $animeFilters)';
}

/// One mode's feed (Ruling 3F-12): its filters, its generation, its key's
/// state, its hero and its rows, eight for TMDB or six for Anime.
///
/// Equal by every field. Its [toString] names states and counts, never an
/// address.
@immutable
final class ExploreModeFeed {
  const ExploreModeFeed({
    required this.filters,
    required this.generation,
    required this.key,
    required this.hero,
    required this.rows,
  });

  /// The mode's filters, for the session.
  final ExploreFilters filters;

  /// Moves at each new generation: new filters, and for TMDB another
  /// language (Ruling 3F-36's `feedGeneration`).
  final int generation;

  /// Whether the mode can ask: TMDB's key, and always usable for Anime,
  /// which needs none.
  final ExploreKeyState key;

  /// The hero's state.
  final ExploreHeroLoad hero;

  /// Each row's state, in the mode's order.
  final List<ExploreRowLoad> rows;

  @override
  bool operator ==(Object other) =>
      other is ExploreModeFeed &&
      other.filters == filters &&
      other.generation == generation &&
      other.key == key &&
      other.hero == hero &&
      listEquals(other.rows, rows);

  @override
  int get hashCode =>
      Object.hash(filters, generation, key, hero, Object.hashAll(rows));

  @override
  String toString() =>
      'ExploreModeFeed(generation $generation, key ${key.name}, $filters, '
      'hero: $hero, rows: ${rows.join(', ')})';
}

/// The state of a mode's key (Ruling 3F-12, R3-43): TMDB's is missing while
/// there is no key, and refused once TMDB has refused it; Anime's is always
/// usable.
enum ExploreKeyState {
  /// The mode can ask.
  usable,

  /// There is no key to ask with.
  missing,

  /// TMDB refused the key.
  refused,
}

/// A row's state (Ruling 3F-12): idle until the page wants it, loading, then
/// shown, empty or failed.
@immutable
sealed class ExploreRowLoad {
  const ExploreRowLoad();
}

/// Not asked yet: the page asks it once it builds the row.
final class ExploreRowIdle extends ExploreRowLoad {
  const ExploreRowIdle();

  @override
  bool operator ==(Object other) => other is ExploreRowIdle;

  @override
  int get hashCode => (ExploreRowIdle).hashCode;

  @override
  String toString() => 'ExploreRowIdle()';
}

/// Asked, and not answered yet.
final class ExploreRowLoading extends ExploreRowLoad {
  const ExploreRowLoading();

  @override
  bool operator ==(Object other) => other is ExploreRowLoading;

  @override
  int get hashCode => (ExploreRowLoading).hashCode;

  @override
  String toString() => 'ExploreRowLoading()';
}

/// Answered with titles: at most [kExploreRowItems], in the answer's order.
final class ExploreRowShown extends ExploreRowLoad {
  const ExploreRowShown(this.items);

  /// The row's titles.
  final List<ExploreItem> items;

  @override
  bool operator ==(Object other) =>
      other is ExploreRowShown && listEquals(other.items, items);

  @override
  int get hashCode => Object.hashAll(items);

  @override
  String toString() => 'ExploreRowShown(${items.length} titles)';
}

/// Answered with no title.
final class ExploreRowEmpty extends ExploreRowLoad {
  const ExploreRowEmpty();

  @override
  bool operator ==(Object other) => other is ExploreRowEmpty;

  @override
  int get hashCode => (ExploreRowEmpty).hashCode;

  @override
  String toString() => 'ExploreRowEmpty()';
}

/// Failed, with the reason a person is told: offline for an outage, else
/// other.
final class ExploreRowFailed extends ExploreRowLoad {
  const ExploreRowFailed(this.reason);

  /// Why it failed.
  final FailureReason reason;

  @override
  bool operator ==(Object other) =>
      other is ExploreRowFailed && other.reason == reason;

  @override
  int get hashCode => Object.hash(ExploreRowFailed, reason);

  @override
  String toString() => 'ExploreRowFailed(${reason.name})';
}

/// The hero's state (Ruling 3F-12): idle until the page shows it, loading,
/// then shown, or none.
@immutable
sealed class ExploreHeroLoad {
  const ExploreHeroLoad();
}

/// Not asked yet: the page asks it once it shows the hero.
final class ExploreHeroIdle extends ExploreHeroLoad {
  const ExploreHeroIdle();

  @override
  bool operator ==(Object other) => other is ExploreHeroIdle;

  @override
  int get hashCode => (ExploreHeroIdle).hashCode;

  @override
  String toString() => 'ExploreHeroIdle()';
}

/// Asked, and not answered yet.
final class ExploreHeroLoading extends ExploreHeroLoad {
  const ExploreHeroLoading();

  @override
  bool operator ==(Object other) => other is ExploreHeroLoading;

  @override
  int get hashCode => (ExploreHeroLoading).hashCode;

  @override
  String toString() => 'ExploreHeroLoading()';
}

/// Answered with slides: at most [kExploreHeroSlides], in the answer's
/// order.
final class ExploreHeroShown extends ExploreHeroLoad {
  const ExploreHeroShown(this.slides);

  /// The hero's slides.
  final List<ExploreSlide> slides;

  @override
  bool operator ==(Object other) =>
      other is ExploreHeroShown && listEquals(other.slides, slides);

  @override
  int get hashCode => Object.hashAll(slides);

  @override
  String toString() => 'ExploreHeroShown(${slides.length} slides)';
}

/// Why a hero has no slide (plan 3S, decision 15): a failure wins over
/// nothing that matches.
enum ExploreNoSlides {
  /// A list it needs failed, and no other gave a title: Retry asks it again
  /// ([ExploreFeed.retryHero]).
  failed,

  /// Nothing matches the mode's filters: Clear takes them off.
  nothingMatches,

  /// The lists answered with nothing, with no filter to blame.
  nothingHere,
}

/// No slide to show, and why.
final class ExploreHeroNone extends ExploreHeroLoad {
  const ExploreHeroNone([this.why = ExploreNoSlides.nothingHere]);

  /// Why there is none.
  final ExploreNoSlides why;

  @override
  bool operator ==(Object other) =>
      other is ExploreHeroNone && other.why == why;

  @override
  int get hashCode => Object.hash(ExploreHeroNone, why);

  @override
  String toString() => 'ExploreHeroNone(${why.name})';
}

/// A title a row holds, as its mode's client gave it: the page shows it
/// through `tmdbBrowseItemOf`, or `aniListBrowseItemOf` in the title
/// language as it stands.
@immutable
sealed class ExploreItem {
  const ExploreItem();
}

/// A film or a series a TMDB list gave.
///
/// Equal by its title. Its [toString] names its kind and its id alone.
final class ExploreTmdbItem extends ExploreItem {
  const ExploreTmdbItem(this.item);

  /// The title, as the list gave it.
  final TmdbListItem item;

  @override
  bool operator ==(Object other) =>
      other is ExploreTmdbItem && other.item == item;

  @override
  int get hashCode => Object.hash(ExploreTmdbItem, item);

  @override
  String toString() => 'ExploreTmdbItem(${item.kind.name} ${item.id})';
}

/// An anime an AniList section gave.
///
/// Equal by its title. Its [toString] names its id alone.
final class ExploreAniListItem extends ExploreItem {
  const ExploreAniListItem(this.media);

  /// The anime, as the section gave it.
  final AniListMedia media;

  @override
  bool operator ==(Object other) =>
      other is ExploreAniListItem && other.media == media;

  @override
  int get hashCode => Object.hash(ExploreAniListItem, media);

  @override
  String toString() => 'ExploreAniListItem(${media.id})';
}

/// A slide the hero shows.
@immutable
sealed class ExploreSlide {
  const ExploreSlide();
}

/// A film or a series of one of TMDB's lists, with what its details give: its
/// logo in the Explore language and up to three genres. A details call that
/// failed leaves both out, the slide on the list's art and title.
///
/// Equal by every field. Its [toString] names its kind, its id and counts.
final class ExploreTmdbSlide extends ExploreSlide {
  const ExploreTmdbSlide({
    required this.item,
    this.logoUrl,
    this.genres = const [],
  });

  /// The title, as the list gave it: its title, art, kind and rating.
  final TmdbListItem item;

  /// Its logo, from its details: none without one, or when they failed.
  final String? logoUrl;

  /// Up to three of its genres' names, from its details.
  final List<String> genres;

  @override
  bool operator ==(Object other) =>
      other is ExploreTmdbSlide &&
      other.item == item &&
      other.logoUrl == logoUrl &&
      listEquals(other.genres, genres);

  @override
  int get hashCode => Object.hash(item, logoUrl, Object.hashAll(genres));

  @override
  String toString() =>
      'ExploreTmdbSlide(${item.kind.name} ${item.id}, '
      '${logoUrl == null ? 'no' : 'a'} logo, ${genres.length} genres)';
}

/// An anime of the hero's row, with what its mapping gives: its logo and its
/// fanart. A mapping that failed leaves both out, the slide on AniList's
/// banner.
///
/// Equal by every field. Its [toString] names its id and what it has.
final class ExploreAniListSlide extends ExploreSlide {
  const ExploreAniListSlide({
    required this.media,
    this.logoUrl,
    this.fanartUrl,
  });

  /// The anime, as the section gave it.
  final AniListMedia media;

  /// Its logo, from its mapping.
  final String? logoUrl;

  /// Its fanart, from its mapping: the slide's backdrop over AniList's
  /// banner.
  final String? fanartUrl;

  @override
  bool operator ==(Object other) =>
      other is ExploreAniListSlide &&
      other.media == media &&
      other.logoUrl == logoUrl &&
      other.fanartUrl == fanartUrl;

  @override
  int get hashCode => Object.hash(media, logoUrl, fanartUrl);

  @override
  String toString() =>
      'ExploreAniListSlide(${media.id}, ${logoUrl == null ? 'no' : 'a'} logo, '
      '${fanartUrl == null ? 'no' : 'a'} fanart)';
}
