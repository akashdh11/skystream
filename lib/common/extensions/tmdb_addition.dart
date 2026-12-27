/// What TMDB knows of an extension's title that the extension didn't send (plan 4D,
/// 4D-R8; plan 4G): [TmdbAddition], and how it joins the title.
library;

import 'package:flutter/foundation.dart' show immutable;
import 'package:sky_core/sky_core.dart' show Actor, TmdbKind;
import 'package:sky_data/sky_data.dart' show TmdbTitlePage;
import 'package:skystream/common/extensions/metadata_titles.dart'
    show tmdbPageItemOf, tmdbSeasonsOf;
import 'package:skystream/common/extensions/title_facts.dart';
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle, ProviderOrigin;
import 'package:skystream/common/metadata/title_ids.dart'
    show TitleIds, sentImdbIdOf;
import 'package:skystream/common/search/search_words.dart' show searchWords;
import 'package:skystream/common/search/title_closeness.dart';

/// What TMDB has of an extension's title. It only ever fills what the extension left
/// empty ([on]).
@immutable
final class TmdbAddition {
  const TmdbAddition({
    required this.facts,
    this.cast = const [],
    this.ids = const TitleIds(),
    this.isOneAnimeEntry = false,
    this.entry,
  });

  final TitleFacts facts;
  final List<Actor> cast;

  /// For subtitles and for skipping an intro.
  final TitleIds ids;

  /// Whether one AniList entry can stand for it: it is a Japanese film, or a
  /// Japanese series of one season.
  final bool isOneAnimeEntry;

  /// Set where the title is an anime's own entry, which is one season or a part of
  /// one: which of TMDB's it is, or null in it where nobody can tell. The rest of
  /// this is the whole show's.
  final ({int? season})? entry;

  /// Whether it has any of the parts that a provider's page fills with it.
  bool get hasParts =>
      cast.isNotEmpty || facts.trailers.isNotEmpty || facts.similar.isNotEmpty;

  /// [title] with this in the place of what its extension didn't say. What that
  /// said stays, and so does what the title is known by.
  ///
  /// People that a provider sent stay as they are (4G-R2). An add-on's get their
  /// photos, and TMDB's others after them.
  LoadedTitle on(LoadedTitle title) {
    final own = title.facts;
    return LoadedTitle(
      ids
          .on(title.item)
          .copyWith(
            cast:
                title.origin is ProviderOrigin &&
                    _named(title.item.cast).isNotEmpty
                ? title.item.cast
                : _castWith(title.item.cast),
          ),
      title.origin,
      facts: own == null
          ? null
          : TitleFacts(
              source: own.source,
              tagline: own.tagline ?? facts.tagline,
              status: own.status ?? facts.status,
              releaseDate: own.releaseDate,
              lastAirDate: own.lastAirDate,
              releaseText: own.releaseText,
              originalTitle: own.originalTitle ?? facts.originalTitle,
              originalLanguage: own.originalLanguage ?? facts.originalLanguage,
              countries: own.countries.isEmpty
                  ? facts.countries
                  : own.countries,
              budget: own.budget ?? facts.budget,
              revenue: own.revenue ?? facts.revenue,
              // They stand in the lines under the story, which are read by now.
              directors: own.directors,
              writers: own.writers,
              creators: own.creators,
              companies: own.companies.isEmpty
                  ? facts.companies
                  : own.companies,
              awards: own.awards,
              trailers: own.trailers.isEmpty ? facts.trailers : own.trailers,
              seasons: own.seasons,
              entry: own.entry,
              opensAt: own.opensAt,
              similar: own.similar.isEmpty ? facts.similar : own.similar,
            ),
    );
  }

  /// The people [sent] by an add-on, in its order, each with the photo and the
  /// part TMDB has, and then TMDB's others. As they came when one of them has a
  /// photo already, or when TMDB knows fewer than half of them: those are the
  /// people of another film, or of another edition of it.
  List<Actor>? _castWith(List<Actor>? sent) {
    final own = _named(sent);
    if (own.isEmpty) return cast.isEmpty ? sent : cast;
    if (own.any((actor) => (actor.image ?? '').trim().isNotEmpty)) return sent;
    if (!_knowsHalfOf(own, cast)) return sent;
    final known = {for (final actor in cast) _nameOf(actor): actor};
    return List.unmodifiable([
      for (final actor in own)
        switch (known.remove(_nameOf(actor))) {
          null => actor,
          final its => Actor(
            name: actor.name,
            image: its.image,
            role: (actor.role ?? '').trim().isEmpty ? its.role : actor.role,
            voiceActor: actor.voiceActor,
            roleIsEnum: actor.roleIsEnum,
          ),
        },
      ...known.values,
    ]);
  }

  @override
  String toString() => 'TmdbAddition($facts, ${cast.length} people)';
}

/// Those of [people] who have a name.
List<Actor> _named(List<Actor>? people) => [
  for (final actor in people ?? const <Actor>[])
    if (actor.name.trim().isNotEmpty) actor,
];

/// What [page] adds to an extension's [title], or null when it is another title's:
/// an extension can send a wrong number.
///
/// The IMDb ids decide where both have one. Else [page] has to have the name,
/// with a film's year at most one apart, or half of the people. The name isn't
/// enough where both name several people and share none: that is a remake.
TmdbAddition? additionOf(LoadedTitle title, TmdbTitlePage page) {
  final item = title.item;
  final details = page.details;
  final theirs = tmdbPageItemOf(page);
  final cast = theirs.cast ?? const <Actor>[];
  final isSame = switch ((sentImdbIdOf(item), details.imdbId)) {
    (final its?, final own?) => its == own,
    _ =>
      isCloseTitle(
                item.title,
                hitYear: item.year,
                names: TitleNames(
                  details.title,
                  others: [?page.originalTitle],
                  isFilm: details.kind == TmdbKind.movie,
                ),
                year: theirs.year,
              ) &&
              !_areOthers(item.cast ?? const [], cast) ||
          _knowsHalfOf(item.cast ?? const [], cast),
  };
  return isSame ? _additionFrom(page, cast) : null;
}

/// What [page] adds to a provider's [title] that was found by its name, kind and
/// year (plan 4G, 4G-R3), or null when something else of it says that it is another
/// title of that name: both name several people and share none, or a film is more
/// than twenty minutes longer or shorter.
///
/// Where it wasn't the [isOnlyOne] of the name for certain, something else has to say
/// that it is the title: half of the people, or a film's length to within three
/// minutes.
TmdbAddition? namedAdditionOf(
  LoadedTitle title,
  TmdbTitlePage page, {
  required bool isOnlyOne,
}) {
  final cast = tmdbPageItemOf(page).cast ?? const <Actor>[];
  final own = title.item.cast ?? const <Actor>[];
  final apart = switch ((title.item.duration, page.runtimeMinutes)) {
    (final its?, final known?)
        when its > 0 && page.details.kind == TmdbKind.movie =>
      (its - known).abs(),
    _ => null,
  };
  if (_areOthers(own, cast) || (apart ?? 0) > 20) return null;
  if (!isOnlyOne &&
      !(apart != null && apart <= 3) &&
      !_knowsHalfOf(own, cast)) {
    return null;
  }
  return _additionFrom(page, cast);
}

/// What [page] adds to an anime that was found by its own entry, which stands for
/// [season] of it (`seasonOfEntry`).
TmdbAddition linkedAdditionOf(TmdbTitlePage page, {required int? season}) =>
    _additionFrom(
      page,
      tmdbPageItemOf(page).cast ?? const [],
      entry: (season: season),
    );

/// What [page], this very title's, adds to it. [cast] are its people.
TmdbAddition _additionFrom(
  TmdbTitlePage page,
  List<Actor> cast, {
  ({int? season})? entry,
}) {
  final details = page.details;
  return TmdbAddition(
    facts: tmdbFactsOf(page),
    cast: cast,
    ids: TitleIds(tmdbId: details.id, imdbId: details.imdbId),
    isOneAnimeEntry:
        page.originalLanguage == 'ja' &&
        (details.kind == TmdbKind.movie ||
            tmdbSeasonsOf(details).where((number) => number > 0).length == 1),
    entry: entry,
  );
}

/// How many of the people an add-on names are looked for: it names the best
/// known first, and TMDB's list ends after thirty.
const int _peopleAsked = 10;

/// Whether half of [own], or more, are among [theirs]. Never when there is none.
bool _knowsHalfOf(List<Actor> own, List<Actor> theirs) {
  final asked = {for (final actor in own.take(_peopleAsked)) _nameOf(actor)};
  final known = {for (final actor in theirs) _nameOf(actor)};
  return asked.isNotEmpty &&
      2 * asked.where(known.contains).length >= asked.length;
}

/// Whether [own] and [theirs] are several people each, and none is in both.
bool _areOthers(List<Actor> own, List<Actor> theirs) {
  final asked = {for (final actor in own.take(_peopleAsked)) _nameOf(actor)};
  final known = {for (final actor in theirs) _nameOf(actor)};
  return asked.length >= 3 && known.length >= 3 && !asked.any(known.contains);
}

/// The name of [actor] without what two writers of it differ in: capitals,
/// accents and the marks between its parts.
String _nameOf(Actor actor) => searchWords(actor.name).join(' ');
