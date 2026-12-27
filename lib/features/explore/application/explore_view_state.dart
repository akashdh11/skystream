/// Explore's view state (plan 3F, Ruling 3F-14): what Explore shows, made by
/// one pure function, [exploreViewStateOf], from the feed's live state, and
/// from the add-ons' catalogs while they show; the chips a mode's filters and
/// languages show ([ExploreChip]); and the stop a TV enters Explore on
/// ([exploreEntryStopOf]).
///
/// It holds no localized string: the screen words each part in the app's
/// language. Hand-written values (Ruling 2J-11), equal by every field, each
/// list item by item. Each `toString` names modes, kinds, ids, codes, counts,
/// states and generations: never a title, an address or a key.
library;

import 'package:flutter/foundation.dart' show immutable, listEquals;
import 'package:sky_core/sky_core.dart'
    show AniListTitle, MultimediaContentType, TitleTarget, TmdbKind, TmdbTitle;
import 'package:sky_data/sky_data.dart' show AniListTitleLanguage;
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/extensions/browsable_catalogs.dart';
import 'package:skystream/common/extensions/failure_reason.dart';
import 'package:skystream/common/metadata/explore_feed.dart';
import 'package:skystream/common/metadata/explore_items.dart';
import 'package:skystream/common/metadata/explore_words.dart';
import 'package:skystream/features/explore/application/explore_catalogs.dart';

/// What Explore shows (Ruling 3F-14): the mode chosen, its filters, the
/// Explore language, the title language, the chips over the page, and the
/// body under the header.
@immutable
final class ExploreViewState {
  const ExploreViewState({
    required this.mode,
    required this.filters,
    required this.language,
    required this.titleLanguage,
    required this.chips,
    this.searches = true,
    this.noStreams = false,
    required this.body,
  });

  /// The mode shown, which the header's source names.
  final ExploreMode mode;

  /// The shown mode's filters, which Filters' count and draft start from.
  final ExploreFilters filters;

  /// The Explore language's tag, one of [kExploreLanguages]: TMDB's titles
  /// are filtered by it.
  final String language;

  /// The language AniList's titles are shown in.
  final AniListTitleLanguage titleLanguage;

  /// The chips in their order: the genre, the year, the rating, then the
  /// Language chip in TMDB mode or the Title Lang chip in Anime mode
  /// (Rulings 3F-10 and 3F-15); over Stremio's page what its rows come from.
  /// The row shows while there is one. None in [ExploreNeedsKey] (Ruling
  /// 3F-64), nor in any other state of Stremio's page.
  final List<ExploreChip> chips;

  /// Whether the header has Search: not while TMDB needs a key, nor in Stremio
  /// mode while no add-on could take part in a search (plan 3S, decision 24).
  final bool searches;

  /// Whether the page says that none of the person's add-ons finds a stream
  /// (plan 3S, decision 24): over Stremio's rows alone.
  final bool noStreams;

  /// What fills Explore under its header.
  final ExploreBody body;

  /// Whether a filter or the Explore language narrows Movies & Shows (plan 3S,
  /// decision 18): it has six rows then, and row 8 another title
  /// (`exploreTmdbRowTitleOf`). Never in Anime mode.
  bool get narrowed =>
      mode == ExploreMode.tmdb &&
      exploreIsNarrowed(filters, language: language);

  /// This view with [body] in its body's place.
  ExploreViewState withBody(ExploreBody body) => ExploreViewState(
    mode: mode,
    filters: filters,
    language: language,
    titleLanguage: titleLanguage,
    chips: chips,
    searches: searches,
    noStreams: noStreams,
    body: body,
  );

  @override
  bool operator ==(Object other) =>
      other is ExploreViewState &&
      other.mode == mode &&
      other.filters == filters &&
      other.language == language &&
      other.titleLanguage == titleLanguage &&
      listEquals(other.chips, chips) &&
      other.searches == searches &&
      other.noStreams == noStreams &&
      other.body == body;

  @override
  int get hashCode => Object.hash(
    mode,
    filters,
    language,
    titleLanguage,
    Object.hashAll(chips),
    searches,
    noStreams,
    body,
  );

  @override
  String toString() =>
      'ExploreViewState(${mode.name}, language: $language, titles in '
      '${titleLanguage.name}, ${filters.count} filters (genre '
      '${filters.genre?.id}, year ${filters.year}, rating ${filters.rating}), '
      'chips: [${chips.join(', ')}]${searches ? '' : ', no search'}'
      '${noStreams ? ', no streams' : ''}, $body)';
}

/// What fills Explore under its header (Ruling 3F-14): the page, TMDB's
/// missing key, the page failed (Ruling 3F-55), or no catalog of the person's
/// add-ons to show (plan 3S, decision 24).
@immutable
sealed class ExploreBody {
  const ExploreBody();
}

/// The page: the hero and the shown mode's rows, at the mode's feed
/// generation.
final class ExplorePage extends ExploreBody {
  const ExplorePage({
    required this.hero,
    required this.rows,
    required this.feedGeneration,
  });

  /// The hero.
  final ExploreHeroView hero;

  /// Each of the mode's rows, in its order: TMDB's eight, Anime's six, and one
  /// for each catalog of the person's add-ons, none while they are waited for.
  final List<ExploreRowView> rows;

  /// The shown mode's feed generation (`ExploreModeFeed.generation`), which
  /// moves at each apply and each language change and at nothing else: the
  /// row slots and the hero ask again when it moves (Ruling 3F-36). Always 0 in
  /// Stremio mode, which has neither.
  final int feedGeneration;

  @override
  bool operator ==(Object other) =>
      other is ExplorePage &&
      other.hero == hero &&
      listEquals(other.rows, rows) &&
      other.feedGeneration == feedGeneration;

  @override
  int get hashCode => Object.hash(hero, Object.hashAll(rows), feedGeneration);

  @override
  String toString() =>
      'ExplorePage(generation $feedGeneration, $hero, rows: '
      '${rows.join(', ')})';
}

/// TMDB mode with its key missing, or [refused] by TMDB (R3-43): Anime mode
/// never needs one.
final class ExploreNeedsKey extends ExploreBody {
  const ExploreNeedsKey({required this.refused});

  /// Whether TMDB refused the key, rather than there being none.
  final bool refused;

  @override
  bool operator ==(Object other) =>
      other is ExploreNeedsKey && other.refused == refused;

  @override
  int get hashCode => Object.hash(ExploreNeedsKey, refused);

  @override
  String toString() => 'ExploreNeedsKey(refused: $refused)';
}

/// The page failed, for [reason] (Ruling 3F-55): no row of the shown mode
/// loading or shown, at least one failed, and either every row that counts
/// failed or one failed offline. Offline when any failed row was offline,
/// else other. A row not asked yet holds nothing back: the page asks each
/// row only as it builds it (Ruling 3F-36). An empty one counts for nothing
/// (plan 3S, decision 17).
///
/// The rows say that they couldn't connect, which one dead server is enough
/// for; [offline], that the device has no connection at all, which it was asked
/// then (plan 3I, decision 22).
final class ExploreFailed extends ExploreBody {
  const ExploreFailed(this.reason, {this.offline = false});

  /// Why the page failed, by its rows.
  final FailureReason reason;

  /// Whether the device said that it has no connection.
  final bool offline;

  @override
  bool operator ==(Object other) =>
      other is ExploreFailed &&
      other.reason == reason &&
      other.offline == offline;

  @override
  int get hashCode => Object.hash(ExploreFailed, reason, offline);

  @override
  String toString() =>
      'ExploreFailed(${reason.name}${offline ? ', device offline' : ''})';
}

/// Stremio's page has no row to show, for [why] (plan 3S, decision 24).
final class ExploreNoCatalogs extends ExploreBody {
  const ExploreNoCatalogs(this.why);

  final ExploreNoRows why;

  @override
  bool operator ==(Object other) =>
      other is ExploreNoCatalogs && other.why == why;

  @override
  int get hashCode => Object.hash(ExploreNoCatalogs, why);

  @override
  String toString() => 'ExploreNoCatalogs(${why.name})';
}

/// Why Stremio's page has no row.
enum ExploreNoRows {
  /// No add-on is switched on.
  noAddons,

  /// None of those that are has a catalog a person can browse.
  noCatalogs,

  /// Every catalog came back with no title: Retry.
  allEmpty,

  /// This launch leaves extensions out.
  off,
}

/// A row's state as the page shows it (Ruling 3F-17): a row not asked yet
/// shows as loading.
enum ExploreRowStatus {
  /// Asked, or about to be: skeletons.
  loading,

  /// Its titles.
  shown,

  /// Answered with no title, or gone while Movies & Shows is narrowed
  /// ([ExploreViewState.narrowed]): not a row of the page (plan 3S, decisions
  /// 17 and 18).
  empty,

  /// Failed, with Retry.
  failed,
}

/// The room that a row of the page takes, by what it shows (plan 3S, decision
/// 17). Everything that counts rows reads it: the page's list, a TV's way into a
/// row, and the page's lead over its last sliver (`exploreRowExtentOf`).
enum ExploreRowShape {
  /// None: a row that came back empty is 0 high, and keeps its index and ids.
  gone,

  /// A title over a rail of posters with two lines under each: a row that loads,
  /// shows or failed.
  posters,

  /// The same with one line under each poster, its title: a catalog's row, and
  /// one that doesn't know its pictures yet.
  titled,

  /// The same with landscape cards: a catalog whose pictures are wide.
  wide,
}

/// A row of the page (Ruling 3F-14): its [index] in the mode's order, its
/// [status], the [reason] it failed for, and its titles, [items]; in Stremio
/// mode the [catalog] it is of too.
@immutable
final class ExploreRowView {
  const ExploreRowView({
    required this.index,
    required this.status,
    this.reason,
    this.items = const [],
    this.catalog,
    this.landscape = false,
    this.host,
  });

  /// The row's place in its mode's order, from 0. In Stremio mode it moves as
  /// add-ons come and go.
  final int index;

  /// The catalog the row is of, in Stremio mode; null in the others.
  final BrowsableCatalog? catalog;

  /// What the row, its stops and its rail are called, whatever its place: the
  /// catalog's id, or the [index] of a row that never moves.
  String get id => catalog?.id ?? '$index';

  /// Whether [catalog]'s cards are landscape ones.
  final bool landscape;

  /// The site whose check the person can clear, after which the row asks again
  /// by itself (`HostChecks.verify`); null for none.
  final String? host;

  /// What the row shows.
  final ExploreRowStatus status;

  /// Why it failed: set only when [status] is failed.
  final FailureReason? reason;

  /// Its titles, as cards show them: some only when [status] is shown, a
  /// TMDB title through `tmdbBrowseItemOf` and an anime through
  /// `aniListBrowseItemOf` in the title language.
  final List<BrowseItem> items;

  /// The room it takes.
  ExploreRowShape get shape => switch (status) {
    ExploreRowStatus.empty => ExploreRowShape.gone,
    _ when catalog == null => ExploreRowShape.posters,
    _ => landscape ? ExploreRowShape.wide : ExploreRowShape.titled,
  };

  @override
  bool operator ==(Object other) =>
      other is ExploreRowView &&
      other.index == index &&
      other.status == status &&
      other.reason == reason &&
      other.catalog == catalog &&
      other.landscape == landscape &&
      other.host == host &&
      listEquals(other.items, items);

  @override
  int get hashCode => Object.hash(
    index,
    status,
    reason,
    catalog,
    landscape,
    host,
    Object.hashAll(items),
  );

  @override
  String toString() {
    final reason = this.reason;
    return 'ExploreRowView($index ${catalog == null ? '' : '$id '}${status.name}'
        '${reason == null ? '' : ' ${reason.name}'}, ${items.length} titles)';
  }
}

/// The hero (Ruling 3F-16): [loading] until it is answered, then its [slides], or
/// [noSlides], why it has none (plan 3S, decision 15).
@immutable
final class ExploreHeroView {
  const ExploreHeroView({
    required this.loading,
    this.slides = const [],
    this.noSlides,
  });

  /// Whether it is yet to be answered: not asked yet, or asked.
  final bool loading;

  /// Its slides, at most [kExploreHeroSlides]: none while it loads, and none
  /// when it has no slide to show.
  final List<ExploreSlideView> slides;

  /// Why it has no slide: null while it loads or shows some.
  final ExploreNoSlides? noSlides;

  /// Whether it has something to press: its slides, or, where it has none, the
  /// Retry or the Clear under the reason.
  bool get hasAction =>
      slides.isNotEmpty ||
      noSlides == ExploreNoSlides.failed ||
      noSlides == ExploreNoSlides.nothingMatches;

  @override
  bool operator ==(Object other) =>
      other is ExploreHeroView &&
      other.loading == loading &&
      other.noSlides == noSlides &&
      listEquals(other.slides, slides);

  @override
  int get hashCode => Object.hash(loading, noSlides, Object.hashAll(slides));

  @override
  String toString() {
    final shown = loading ? 'loading' : '${slides.length} slides';
    return 'ExploreHeroView(${[shown, ?noSlides?.name].join(', ')})';
  }
}

/// A slide of the hero (Ruling 3F-16): the title it opens, [target], its
/// [title], its [backdropUrl] and [logoUrl], its [type], up to three
/// [genres], its [year], and TMDB's [rating] or the add-on it is from,
/// [provider].
@immutable
final class ExploreSlideView {
  const ExploreSlideView({
    required this.target,
    required this.title,
    required this.type,
    this.backdropUrl,
    this.logoUrl,
    this.genres = const [],
    this.year,
    this.rating,
    this.provider,
  });

  /// The title its More info opens: a `TmdbTitle`, an `AniListTitle` or a
  /// `StremioTitle`.
  final TitleTarget target;

  /// Its title: TMDB's in en-US, an anime's in the title language.
  final String title;

  /// A film's, a series' or an anime's: the badge's word.
  final MultimediaContentType type;

  /// Its backdrop: TMDB's list's art, or an anime's fanart, else its banner, or
  /// an add-on's background, else its poster.
  final String? backdropUrl;

  /// Its logo: from TMDB's details, from ani.zip's mapping, or the add-on's.
  final String? logoUrl;

  /// Up to three of its genres' names, after its type.
  final List<String> genres;

  /// The year it came out, as its card has it, or null for none.
  final int? year;

  /// TMDB's vote average while it is above 0; none in the other modes
  /// (R-SRCH-01).
  final double? rating;

  /// The name of the add-on whose catalog it is from; null in the other modes,
  /// whose source the header names.
  final String? provider;

  @override
  bool operator ==(Object other) =>
      other is ExploreSlideView &&
      other.target == target &&
      other.title == title &&
      other.type == type &&
      other.backdropUrl == backdropUrl &&
      other.logoUrl == logoUrl &&
      listEquals(other.genres, genres) &&
      other.year == year &&
      other.rating == rating &&
      other.provider == provider;

  @override
  int get hashCode => Object.hash(
    target,
    title,
    type,
    backdropUrl,
    logoUrl,
    Object.hashAll(genres),
    year,
    rating,
    provider,
  );

  @override
  String toString() =>
      'ExploreSlideView(${_targetOf(target)}, ${type.name}, '
      '${backdropUrl == null ? 'no' : 'a'} backdrop, '
      '${logoUrl == null ? 'no' : 'a'} logo, ${genres.length} genres'
      '${rating == null ? '' : ', rated'})';
}

/// A chip over the page (Rulings 3F-10 and 3F-15): a filter or a language
/// in force, or what Stremio's page is made of. Each but the Title Lang chip
/// and that one has a × that removes it.
@immutable
sealed class ExploreChip {
  const ExploreChip();
}

/// The genre filter, [genre].
final class ExploreGenreChip extends ExploreChip {
  const ExploreGenreChip(this.genre);

  /// The genre the titles are filtered by.
  final ExploreGenre genre;

  @override
  bool operator ==(Object other) =>
      other is ExploreGenreChip && other.genre == genre;

  @override
  int get hashCode => Object.hash(ExploreGenreChip, genre);

  @override
  String toString() => 'ExploreGenreChip(${genre.id})';
}

/// The year filter, [year].
final class ExploreYearChip extends ExploreChip {
  const ExploreYearChip(this.year);

  /// The year of release or of first airing.
  final int year;

  @override
  bool operator ==(Object other) =>
      other is ExploreYearChip && other.year == year;

  @override
  int get hashCode => Object.hash(ExploreYearChip, year);

  @override
  String toString() => 'ExploreYearChip($year)';
}

/// The rating filter, [rating], the least whole stars out of 10.
final class ExploreRatingChip extends ExploreChip {
  const ExploreRatingChip(this.rating);

  /// The least rating.
  final int rating;

  @override
  bool operator ==(Object other) =>
      other is ExploreRatingChip && other.rating == rating;

  @override
  int get hashCode => Object.hash(ExploreRatingChip, rating);

  @override
  String toString() => 'ExploreRatingChip($rating)';
}

/// The Explore language, [language], in TMDB mode while it isn't en-US: its
/// × resets en-US (R3-41). It is no filter, so neither counted nor cleared.
///
/// Equal by the language's code.
final class ExploreLanguageChip extends ExploreChip {
  const ExploreLanguageChip(this.language);

  /// The language, as [kExploreLanguages] lists it: the chip shows its
  /// English name.
  final ExploreLanguage language;

  @override
  bool operator ==(Object other) =>
      other is ExploreLanguageChip && other.language.code == language.code;

  @override
  int get hashCode => Object.hash(ExploreLanguageChip, language.code);

  @override
  String toString() => 'ExploreLanguageChip(${language.code})';
}

/// The title language, [language], in Anime mode always: a text chip with no
/// ×, so no stop (SRCH-18, R3-46). It is no filter, so neither counted nor
/// cleared.
final class ExploreTitleLanguageChip extends ExploreChip {
  const ExploreTitleLanguageChip(this.language);

  /// The language AniList's titles are shown in.
  final AniListTitleLanguage language;

  @override
  bool operator ==(Object other) =>
      other is ExploreTitleLanguageChip && other.language == language;

  @override
  int get hashCode => Object.hash(ExploreTitleLanguageChip, language);

  @override
  String toString() => 'ExploreTitleLanguageChip(${language.name})';
}

/// What Stremio's rows come from (plan 3S, decision 24): how many [catalogs] of
/// how many [addons], and the add-on's [name] and [icon] while there is one. It
/// counts every catalog, so it stays the same while empty rows go. Text, with
/// no ×.
final class ExploreAddonsChip extends ExploreChip {
  const ExploreAddonsChip({
    required this.addons,
    required this.catalogs,
    this.name,
    this.icon,
  });

  final int addons;
  final int catalogs;
  final String? name;

  /// The address of the icon, or null for none.
  final String? icon;

  @override
  bool operator ==(Object other) =>
      other is ExploreAddonsChip &&
      other.addons == addons &&
      other.catalogs == catalogs &&
      other.name == name &&
      other.icon == icon;

  @override
  int get hashCode => Object.hash(addons, catalogs, name, icon);

  @override
  String toString() => 'ExploreAddonsChip($catalogs of $addons add-ons)';
}

/// What Explore shows of [feed] (Ruling 3F-14): its mode, the mode's
/// filters, both languages, the chips, and the body:
/// - TMDB mode with its key missing is [ExploreNeedsKey], and with its key
///   refused `ExploreNeedsKey(refused: true)`. Anime mode never needs one;
/// - with no row of the mode loading or shown, at least one failed, and
///   either every row that counts failed or one failed offline,
///   [ExploreFailed]: offline when any failed row was offline, else other
///   (Ruling 3F-55). A row not asked yet holds nothing back, and an empty one
///   doesn't count (plan 3S, decision 17);
/// - else the page, at the mode's generation. A row not asked yet reads as
///   loading, as does a hero not asked yet: the page asks each as it builds
///   it (Ruling 3F-36). A row that is gone while the mode is narrowed, which
///   nothing asks, reads as empty (plan 3S, decision 18).
///
/// Stremio mode shows [catalogs], which its caller hears while the mode shows
/// ([_catalogsViewOf]); until they are heard it waits, as for add-ons that
/// still load.
///
/// [ExploreNeedsKey] has no chip, whatever the filters and the language
/// held: with no key nothing is filtered, and Filters is hidden (Ruling
/// 3F-64). Every reader of the chips, the chip row among them, reads that.
ExploreViewState exploreViewStateOf(
  ExploreFeedLive feed, [
  ExploreCatalogsState? catalogs,
]) {
  final mode = feed.mode;
  if (mode == ExploreMode.stremio) return _catalogsViewOf(feed, catalogs);
  final shown = feed.feedOf(mode);
  final body = _bodyOf(feed);
  final needsKey = body is ExploreNeedsKey;
  return ExploreViewState(
    mode: mode,
    filters: shown.filters,
    language: feed.language,
    titleLanguage: feed.titleLanguage,
    chips: needsKey ? const [] : _chipsOf(feed),
    searches: !needsKey,
    body: body,
  );
}

/// The stop a TV enters Explore on, as [view] shows (Ruling 3F-14; plan 3S,
/// decision 13):
/// - the hero, `explore-hero.art`, while it shows a slide or is still to land:
///   until then it has no stop, and first focus waits for it. With no slide, its
///   Retry or its Clear takes that stop;
/// - with nothing to press there, the first row that isn't empty: its card 1,
///   `explore-<mode>.<k>.0`, whose id a loading row's first skeleton holds
///   (Ruling 3F-34), or its Retry, `explore-<mode>.<k>.retry`, when it failed;
/// - with no such row, the header's Search, `explore-search`, or its source,
///   `explore-source`, where there is no Search;
/// - the state's button, `explore-state.<button>`: `anime` for
///   [ExploreNeedsKey]; `retry` for [ExploreFailed] and for catalogs that are
///   all empty; `addons` where there is no add-on or none with a catalog; and
///   the header's source where extensions are off, which has none.
String exploreEntryStopOf(ExploreViewState view) {
  final mode = view.mode.name;
  switch (view.body) {
    case ExploreNeedsKey():
      return 'explore-state.anime';
    case ExploreFailed():
      return 'explore-state.retry';
    case ExploreNoCatalogs(:final why):
      return switch (why) {
        ExploreNoRows.noAddons ||
        ExploreNoRows.noCatalogs => 'explore-state.addons',
        ExploreNoRows.allEmpty => 'explore-state.retry',
        ExploreNoRows.off => 'explore-source',
      };
    case ExplorePage(:final hero, :final rows):
      if (hero.loading || hero.hasAction) return 'explore-hero.art';
      for (final row in rows) {
        switch (row.status) {
          case ExploreRowStatus.empty:
            continue;
          case ExploreRowStatus.failed:
            return 'explore-$mode.${row.id}.retry';
          case ExploreRowStatus.loading || ExploreRowStatus.shown:
            return 'explore-$mode.${row.id}.0';
        }
      }
      return view.searches ? 'explore-search' : 'explore-source';
  }
}

/// The most genres a slide shows: the hero's badges take up to three
/// (Ruling 3F-16).
const int _slideGenres = 3;

/// [feed]'s chips, in the chip row's order (Ruling 3F-15): the shown mode's
/// genre, year and rating; then, in TMDB mode, the Explore language while it
/// isn't en-US and [kExploreLanguages] lists it, or, in Anime mode, the
/// title language always.
List<ExploreChip> _chipsOf(ExploreFeedLive feed) {
  final ExploreFilters(:genre, :year, :rating) = feed.feedOf(feed.mode).filters;
  final language = switch (feed.mode) {
    ExploreMode.tmdb when feed.language != kExploreDefaultLanguage =>
      _listedLanguageOf(feed.language),
    _ => null,
  };
  return List.unmodifiable([
    if (genre != null) ExploreGenreChip(genre),
    if (year != null) ExploreYearChip(year),
    if (rating != null) ExploreRatingChip(rating),
    if (language != null) ExploreLanguageChip(language),
    if (feed.mode == ExploreMode.anime)
      ExploreTitleLanguageChip(feed.titleLanguage),
  ]);
}

/// The language [kExploreLanguages] lists under [code], or none: a code it
/// doesn't list has no chip, and no name stands in for it.
ExploreLanguage? _listedLanguageOf(String code) {
  for (final language in kExploreLanguages) {
    if (language.code == code) return language;
  }
  return null;
}

/// The body of the mode [feed] shows.
ExploreBody _bodyOf(ExploreFeedLive feed) {
  final ExploreFeedLive(:mode, :titleLanguage) = feed;
  final shown = feed.feedOf(mode);
  if (mode == ExploreMode.tmdb) {
    switch (shown.key) {
      case ExploreKeyState.missing:
        return const ExploreNeedsKey(refused: false);
      case ExploreKeyState.refused:
        return const ExploreNeedsKey(refused: true);
      case ExploreKeyState.usable:
        break;
    }
  }
  final narrowed = exploreIsNarrowed(shown.filters, language: feed.language);
  final rows = [
    for (final (index, row) in shown.rows.indexed)
      mode == ExploreMode.tmdb && !exploreHasTmdbRow(index, narrowed: narrowed)
          ? const ExploreRowEmpty()
          : row,
  ];
  if (_failureOf(rows) case final reason?) return ExploreFailed(reason);
  return ExplorePage(
    hero: _heroOf(shown.hero, titleLanguage),
    rows: List.unmodifiable([
      for (final (index, row) in rows.indexed)
        _rowOf(index, row, titleLanguage),
    ]),
    feedGeneration: shown.generation,
  );
}

/// Stremio mode over [state], null until it is heard (plan 3S, decision 24):
/// - while an add-on is still registering, a page whose hero loads, with no
///   row;
/// - with no catalog to show, or with every one empty, [ExploreNoCatalogs];
/// - every row failed, [ExploreFailed], by the rule of the other modes
///   ([_failureOf]). A row that the person can bring back by clearing a site's
///   check keeps the page, since its Verify is there alone;
/// - else the page. Its hero that found no title with a picture failed when a
///   row did.
///
/// Search shows while an add-on takes one or serves streams, and while that
/// isn't known.
ExploreViewState _catalogsViewOf(
  ExploreFeedLive feed,
  ExploreCatalogsState? state,
) {
  final known = state?.catalogs;
  final listed = known is BrowsableCatalogsListed ? known : null;
  final body = _catalogsBodyOf(state);
  final page = listed != null && body is ExplorePage;
  return ExploreViewState(
    mode: ExploreMode.stremio,
    filters: const ExploreFilters(),
    language: feed.language,
    titleLanguage: feed.titleLanguage,
    chips: page ? List.unmodifiable([_addonsChipOf(listed)]) : const [],
    searches: listed == null
        ? known is! BrowsableCatalogsOff
        : listed.searches || listed.servesStreams,
    noStreams: page && !listed.servesStreams,
    body: body,
  );
}

/// What [listed]'s rows come from: an add-on by its name when it is the one.
ExploreAddonsChip _addonsChipOf(BrowsableCatalogsListed listed) {
  final BrowsableCatalogsListed(:catalogs, :addonCount) = listed;
  final only = addonCount == 1 ? catalogs.first : null;
  return ExploreAddonsChip(
    addons: addonCount,
    catalogs: catalogs.length,
    name: only?.addonName,
    icon: only?.addonIcon,
  );
}

/// The body of Stremio mode over [state].
ExploreBody _catalogsBodyOf(ExploreCatalogsState? state) {
  final rows = state?.rows ?? const <CatalogRow>[];
  switch (state?.catalogs) {
    case BrowsableCatalogsOff():
      return const ExploreNoCatalogs(ExploreNoRows.off);
    case BrowsableCatalogsListed(:final catalogs, :final hasAddons)
        when catalogs.isEmpty:
      return ExploreNoCatalogs(
        hasAddons ? ExploreNoRows.noCatalogs : ExploreNoRows.noAddons,
      );
    case BrowsableCatalogsListed()
        when rows.isNotEmpty &&
            rows.every((row) => row.load is CatalogRowEmpty):
      return const ExploreNoCatalogs(ExploreNoRows.allEmpty);
    case BrowsableCatalogsListed() || BrowsableCatalogsWaiting() || null:
      break;
  }
  final failed = rows.any((row) => row.load is CatalogRowFailed);
  final clears = rows.any(
    (row) => switch (row.load) {
      CatalogRowFailed(:final host) => host != null,
      _ => false,
    },
  );
  if (failed && !clears) {
    final reason = _failureOf([for (final row in rows) _loadOf(row.load)]);
    if (reason != null) return ExploreFailed(reason);
  }
  return ExplorePage(
    hero: switch (state?.hero) {
      null || CatalogHeroWaiting() => const ExploreHeroView(loading: true),
      final CatalogHeroShown hero => ExploreHeroView(
        loading: false,
        slides: List.unmodifiable([
          for (final (at, item) in hero.slides.indexed)
            _catalogSlideOf(item, hero.catalog.addonName, hero.genres[at]),
        ]),
      ),
      CatalogHeroNone() => ExploreHeroView(
        loading: false,
        noSlides: failed ? ExploreNoSlides.failed : ExploreNoSlides.nothingHere,
      ),
    },
    rows: List.unmodifiable([
      for (final (index, row) in rows.indexed) _catalogRowOf(index, row),
    ]),
    feedGeneration: 0,
  );
}

/// [load] as a row of the other modes has it, for [_failureOf] alone.
ExploreRowLoad _loadOf(CatalogRowLoad load) => switch (load) {
  CatalogRowIdle() => const ExploreRowIdle(),
  CatalogRowLoading() => const ExploreRowLoading(),
  CatalogRowShown() => const ExploreRowShown([]),
  CatalogRowEmpty() => const ExploreRowEmpty(),
  CatalogRowFailed(:final reason) => ExploreRowFailed(reason),
};

/// Row [index] of Stremio's page, [row].
ExploreRowView _catalogRowOf(int index, CatalogRow row) {
  final CatalogRow(:catalog, :load, :landscape) = row;
  return ExploreRowView(
    index: index,
    catalog: catalog,
    landscape: landscape,
    status: switch (load) {
      CatalogRowIdle() || CatalogRowLoading() => ExploreRowStatus.loading,
      CatalogRowShown() => ExploreRowStatus.shown,
      CatalogRowEmpty() => ExploreRowStatus.empty,
      CatalogRowFailed() => ExploreRowStatus.failed,
    },
    items: load is CatalogRowShown ? load.items : const [],
    reason: load is CatalogRowFailed ? load.reason : null,
    host: load is CatalogRowFailed ? load.host : null,
  );
}

/// [item] of [addon]'s catalog as the hero shows it, with its [genres]: its
/// background, else its poster, and no rating, since no one says whose it is.
ExploreSlideView _catalogSlideOf(
  BrowseItem item,
  String addon,
  List<String> genres,
) => ExploreSlideView(
  target: item.target,
  title: item.title,
  type: item.type ?? MultimediaContentType.other,
  backdropUrl: item.backdropUrl ?? item.posterUrl,
  logoUrl: item.logoUrl,
  genres: genres,
  year: item.year,
  provider: addon,
);

/// Why the page of [rows] failed (Ruling 3F-55), or none while it shows:
/// - a row loading or shown keeps the page;
/// - an empty row counts for nothing: it isn't on the page (plan 3S, decision
///   17);
/// - else, with at least one row failed, offline when any failed row was
///   offline, and other when none was and each row was asked.
///
/// So a page opened offline fails as soon as the rows it asked have failed,
/// and a lasting other failure of the first rows still shows the page, whose
/// rows below ask as their slots are built. The hero counts for nothing.
FailureReason? _failureOf(List<ExploreRowLoad> rows) {
  var asked = true;
  FailureReason? failed;
  for (final row in rows) {
    switch (row) {
      case ExploreRowLoading() || ExploreRowShown():
        return null;
      case ExploreRowEmpty():
        break;
      case ExploreRowIdle():
        asked = false;
      case ExploreRowFailed(:final reason):
        if (failed != FailureReason.offline) failed = reason;
    }
  }
  return asked || failed == FailureReason.offline ? failed : null;
}

/// Row [index] in the state [load], its anime titled in [titleLanguage]: a
/// row not asked yet reads as loading.
ExploreRowView _rowOf(
  int index,
  ExploreRowLoad load,
  AniListTitleLanguage titleLanguage,
) => switch (load) {
  ExploreRowIdle() || ExploreRowLoading() => ExploreRowView(
    index: index,
    status: ExploreRowStatus.loading,
  ),
  ExploreRowShown(:final items) => ExploreRowView(
    index: index,
    status: ExploreRowStatus.shown,
    items: List.unmodifiable([
      for (final item in items) _itemOf(item, titleLanguage),
    ]),
  ),
  ExploreRowEmpty() => ExploreRowView(
    index: index,
    status: ExploreRowStatus.empty,
  ),
  ExploreRowFailed(:final reason) => ExploreRowView(
    index: index,
    status: ExploreRowStatus.failed,
    reason: reason,
  ),
};

/// [item] as a card shows it: an anime in [titleLanguage].
BrowseItem _itemOf(ExploreItem item, AniListTitleLanguage titleLanguage) =>
    switch (item) {
      ExploreTmdbItem(:final item) => tmdbBrowseItemOf(item),
      ExploreAniListItem(:final media) => aniListBrowseItemOf(
        media,
        titleLanguage,
      ),
    };

/// The hero in the state [load], its anime titled in [titleLanguage]: a hero
/// not asked yet reads as loading.
ExploreHeroView _heroOf(
  ExploreHeroLoad load,
  AniListTitleLanguage titleLanguage,
) => switch (load) {
  ExploreHeroIdle() ||
  ExploreHeroLoading() => const ExploreHeroView(loading: true),
  ExploreHeroShown(:final slides) => ExploreHeroView(
    loading: false,
    slides: List.unmodifiable([
      for (final slide in slides) _slideOf(slide, titleLanguage),
    ]),
  ),
  ExploreHeroNone(:final why) => ExploreHeroView(loading: false, noSlides: why),
};

/// [slide] as the hero shows it (Ruling 3F-16):
/// - TMDB's: its title, the list's backdrop, the details' logo and genres,
///   its year, and its vote average while it is above 0;
/// - an anime's: its title in [titleLanguage], its fanart else its banner,
///   the mapping's logo, the first three of its genres, and the year its card
///   has, none before it is released ([aniListBrowseItemOf]), with no rating.
ExploreSlideView _slideOf(
  ExploreSlide slide,
  AniListTitleLanguage titleLanguage,
) {
  switch (slide) {
    case ExploreTmdbSlide(:final item, :final logoUrl, :final genres):
      return ExploreSlideView(
        target: TmdbTitle(item.kind, item.id, name: item.title),
        title: item.title,
        type: switch (item.kind) {
          TmdbKind.movie => MultimediaContentType.movie,
          TmdbKind.tv => MultimediaContentType.series,
        },
        backdropUrl: item.backdropUrl,
        logoUrl: logoUrl,
        genres: List.unmodifiable(genres.take(_slideGenres)),
        year: item.year,
        rating: switch (item.voteAverage) {
          final score? when score > 0 => score,
          _ => null,
        },
      );
    case ExploreAniListSlide(:final media, :final logoUrl, :final fanartUrl):
      final title = media.title(titleLanguage);
      return ExploreSlideView(
        target: AniListTitle(media.id, name: title),
        title: title,
        type: media.isMovie
            ? MultimediaContentType.movie
            : MultimediaContentType.anime,
        backdropUrl: fanartUrl ?? media.bannerUrl,
        logoUrl: logoUrl,
        genres: List.unmodifiable(media.genres.take(_slideGenres)),
        year: aniListBrowseItemOf(media, titleLanguage).year,
      );
  }
}

/// [target] by its kind and id alone: never its name.
String _targetOf(TitleTarget target) => switch (target) {
  TmdbTitle(:final kind, :final id) => 'tmdb ${kind.name} $id',
  AniListTitle(:final id) => 'anilist $id',
  _ => target.runtimeType.toString(),
};
