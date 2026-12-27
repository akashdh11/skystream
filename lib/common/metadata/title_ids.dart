/// The ids of a title whose source sent none, found by its name (plan 4D,
/// 4D-R13): for subtitles and the trackers, and AniList's for skipping intros.
///
/// **A wrong id marks another film as watched** in the person's account, and
/// nothing after this can tell a found id from a given one. So: in doubt, none.
library;

import 'dart:collection' show LinkedHashMap;

import 'package:flutter/foundation.dart' show immutable;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart'
    show
        Episode,
        MultimediaContentType,
        MultimediaItem,
        TmdbKind,
        kTmdbItemSource;
import 'package:sky_data/sky_data.dart' show PrefKeys, TmdbClient, TmdbListItem;
import 'package:sky_extensions/sky_extensions.dart'
    show CallScope, stremioHasNumber, stremioNameIsATitles;
import 'package:skystream/common/extensions/metadata_titles.dart'
    show withScopeToken;
import 'package:skystream/common/metadata/metadata_providers.dart'
    show tmdbClientProvider;
import 'package:skystream/common/search/title_closeness.dart';
import 'package:skystream/common/settings/setting_value.dart' show PrefValue;
import 'package:skystream/common/tracking/anime_id_lookup.dart';

part 'title_ids.g.dart';

/// The IMDb id an extension sent with [item]. Some send an empty one where they have
/// none.
String? sentImdbIdOf(MultimediaItem item) => switch (item.imdbId?.trim()) {
  null || '' => null,
  final id => id,
};

/// A title of TMDB's as its own page knows it, with its IMDb id and its length: it goes
/// along to the page of an extension that somebody opens from there.
typedef KnownTitle = ({TmdbListItem title, String? imdbId, int? minutes});

/// The ids of [known], where [item] is surely that title, or null. Nobody is asked.
///
/// The page it was opened from is no proof: an extension can have another film of the
/// name. So [item] needs its name with nothing else, its kind and its very year
/// ([isTitleAlone]), and has to be one that is looked up by its name at all. Two films of
/// one name can come out in one year: where both lengths are known, they decide. An anime
/// isn't taken: its years are its seasons'.
TitleIds? idsOfKnown(MultimediaItem item, KnownTitle? known) {
  if (known == null ||
      item.tmdbId != null ||
      sentImdbIdOf(item) != null ||
      item.contentType == MultimediaContentType.anime) {
    return null;
  }
  final (:title, :imdbId, :minutes) = known;
  final year = title.year;
  if (year == null || TitleIdFinder._askedAs(item)?.kind != title.kind) {
    return null;
  }
  final isFilm = title.kind == TmdbKind.movie;
  final isIt = isTitleAlone(
    item.title,
    hitYear: item.year,
    names: TitleNames(
      title.title,
      others: [?title.originalTitle],
      isFilm: isFilm,
    ),
    year: year,
  );
  if (!isIt || isFilm && _isOtherLength(item.duration, minutes)) return null;
  return TitleIds(tmdbId: title.id, imdbId: imdbId);
}

/// Whether two films of [one] and [other] minutes can't be the same, where both are said.
/// Another cut of a film, or one that runs faster on TV, is a few minutes off.
bool _isOtherLength(int? one, int? other) =>
    one != null &&
    other != null &&
    one > 0 &&
    other > 0 &&
    (one - other).abs() > 20;

/// The ids found for a title that its source didn't send.
@immutable
final class TitleIds {
  const TitleIds({this.tmdbId, this.imdbId, this.aniListId});

  final int? tmdbId;
  final String? imdbId;
  final int? aniListId;

  /// [item], played as [episode] where it has any, with these ids where it has
  /// none of its own. Nothing else of it changes: its address, which the history,
  /// the bookmark and a download are kept by, stays.
  ///
  /// The AniList id goes under `anilistId`, which the skipping of intros reads
  /// and no tracker does: they take `anilist` for the source's own word, and
  /// would write to that entry whatever episode this is. They look one up
  /// themselves, and know when it doesn't fit. A Special goes without: the skip
  /// times are those of the show's episode of the same number.
  MultimediaItem on(MultimediaItem item, {Episode? episode}) => item.copyWith(
    tmdbId: item.tmdbId ?? tmdbId,
    imdbId: sentImdbIdOf(item) ?? imdbId,
    syncData:
        aniListId == null || hasAniListId(item) || isSpecial(item, episode)
        ? null
        : {...?item.syncData, 'anilistId': '$aniListId'},
  );

  /// Whether [episode] stands beside [item]'s seasons. In a list without any, 0
  /// only says that no season was given.
  static bool isSpecial(MultimediaItem item, Episode? episode) =>
      episode != null &&
      episode.season < 1 &&
      (item.source == kTmdbItemSource ||
          (item.episodes ?? const <Episode>[]).any((it) => it.season > 0));

  @override
  bool operator ==(Object other) =>
      other is TitleIds &&
      other.tmdbId == tmdbId &&
      other.imdbId == imdbId &&
      other.aniListId == aniListId;

  @override
  int get hashCode => Object.hash(tmdbId, imdbId, aniListId);

  /// Which of them there are, without their values.
  @override
  String toString() =>
      'TitleIds(${[if (tmdbId != null) 'TMDB', if (imdbId != null) 'IMDb', if (aniListId != null) 'AniList'].join(', ')})';
}

/// Whether [item] names its AniList entry, under any of the keys that the
/// player reads it by.
bool hasAniListId(MultimediaItem item) =>
    _aniListKeys.any((key) => item.syncData?[key] != null);

/// The AniList id that [item] names, under the first of those keys, or null when it
/// is no number.
int? aniListIdIn(MultimediaItem item) {
  final said = _aniListKeys.map((key) => item.syncData?[key]).nonNulls;
  final id = said.isEmpty ? null : int.tryParse(said.first);
  return id != null && id > 0 ? id : null;
}

const _aniListKeys = ['anilist', 'anilistId', 'anilist_id'];

/// The one of [found] that is the title a site calls [name], of [year], or null
/// when none is for certain.
///
/// It is of [kind], and [name] is its name and nothing that makes it another
/// title's ([nameIn]). v2 counted the words two names share, so that "Scary
/// Movie 3" was near enough to "Scary Movie 4".
///
/// The year is [year], else the one that stands in [name]:
/// - **A film's** is at most one apart, since a film comes out in one country
///   before another. The nearest wins. One that is two or three years off, as a
///   site that gives the day a film came to its own country, counts only when no
///   other film has the name.
/// - **A series'** can be the season's, so any later one fits a single series of
///   the name. Among several it has to be the year they began.
/// - **Without one,** or with two as near, it is only the single title of the
///   name.
///
/// Where [found] [isAll] that has been found, that is. Of a name as common as
/// "Home" there are more, and another of the name may be among those: then only
/// the year itself will do.
TmdbListItem? sameTitleIn(
  Iterable<TmdbListItem> found, {
  required String name,
  int? year,
  required TmdbKind kind,
  required bool isAll,
}) {
  final isFilm = kind == TmdbKind.movie;
  final named = <({TmdbListItem item, int? apart})>[];
  for (final item in found) {
    if (item.kind != kind) continue;
    final match = nameIn(
      name,
      TitleNames(item.title, others: [?item.originalTitle], isFilm: isFilm),
    );
    if (match == null) continue;
    final asked = year ?? match.year;
    final its = item.year;
    named.add((
      item: item,
      apart: asked == null || its == null ? null : asked - its,
    ));
  }
  if (named.isEmpty) return null;
  if (!isAll) {
    final exact = named.where((one) => one.apart == 0);
    return exact.length == 1 ? exact.single.item : null;
  }
  final near = [
    for (final one in named)
      if (one.apart case final apart? when apart.abs() <= 1)
        (item: one.item, apart: apart.abs()),
  ];
  if (near.isNotEmpty) {
    final exact = near.where((one) => one.apart == 0).toList();
    final nearest = exact.isEmpty ? near : exact;
    return nearest.length == 1 ? nearest.single.item : null;
  }
  if (named.length > 1) return null;
  final (:item, :apart) = named.single;
  return apart == null || (isFilm ? apart.abs() <= 3 : apart > 0) ? item : null;
}

/// Finds the ids of titles, and keeps what it found for as long as the app runs.
@Riverpod(keepAlive: true)
TitleIdFinder titleIdFinder(Ref ref) => TitleIdFinder(
  tmdb: () => ref.read(tmdbClientProvider),
  anime: () =>
      ref.read(const PrefValue(PrefKeys.animeSkipIntegrationEnabled).current)
      ? ref.read(animeIdLookupProvider)
      : null,
);

/// Finds the ids of titles that came without.
///
/// It keeps the last hundred answers, "none" among them. A search that failed
/// is no answer: the title's next page asks again.
class TitleIdFinder {
  /// [tmdb] and [anime] are read at each call. [anime] gives null while nobody
  /// needs an anime's id: the service that skips intros by it is off.
  TitleIdFinder({
    required TmdbClient Function() tmdb,
    required AnimeIdLookup? Function() anime,
  }) : _tmdb = tmdb,
       _anime = anime;

  final TmdbClient Function() _tmdb;
  final AnimeIdLookup? Function() _anime;

  final _named =
      _Answers<
        (TmdbKind, String, int?),
        ({TitleIds ids, bool isJapaneseFilm})
      >();
  final _aniList = _Answers<({String imdbId, bool isFilm}), int>();

  /// What there is to find for [item], as the player is handed it: first what
  /// its name finds at TMDB, then that with an anime's AniList id. None at all
  /// when there is nothing to find, or nothing certain.
  ///
  /// - **By its name** only when it has neither a TMDB nor an IMDb id, and its
  ///   type says whether it is a film or a series. A channel is neither, live or
  ///   a list of videos. A title that a site gave a season's name, "Attack on
  ///   Titan Season 3", has its episodes in that season, or it isn't looked up:
  ///   its episode 1 would be marked as the show's first.
  /// - **An AniList id,** by the IMDb id it has by then, only for one that
  ///   [isAnime] and is no later season: each is an entry of its own there, and
  ///   what skips the intros doesn't look at the season. A site calls an anime's
  ///   film a film like any other, so one that TMDB knows as Japanese by its name
  ///   counts too.
  ///
  /// Where the page was opened from [known]'s, and it is that ([idsOfKnown]), no name is
  /// looked up.
  ///
  /// It throws what TMDB's client throws, `TmdbNoKey` with nothing asked. When
  /// [scope] is cancelled it ends.
  Stream<TitleIds> find(
    MultimediaItem item, {
    required bool isAnime,
    KnownTitle? known,
    required CallScope scope,
  }) async* {
    var ids = const TitleIds();
    var isJapaneseFilm = false;
    final sent = sentImdbIdOf(item);
    if (idsOfKnown(item, known) case final its?) {
      ids = its;
      isJapaneseFilm =
          known!.title.kind == TmdbKind.movie &&
          known.title.originalLanguage == 'ja';
      yield ids;
    } else if (item.tmdbId == null && sent == null) {
      final found = await _byName(item, scope);
      if (found == null || scope.isCancelled) return;
      (:ids, :isJapaneseFilm) = found;
      yield ids;
    }
    if (!isAnime && !isJapaneseFilm || hasAniListId(item)) return;
    final isFilm = item.contentType == MultimediaContentType.movie;
    if (seasonIn(item.title) case (:final season, :final part)?
        when !isFilm && (season != 1 || part != null)) {
      return;
    }
    final aniListId = await _aniListIdOf(sent ?? ids.imdbId, isFilm: isFilm);
    if (aniListId == null || scope.isCancelled) return;
    yield TitleIds(
      tmdbId: ids.tmdbId,
      imdbId: ids.imdbId,
      aniListId: aniListId,
    );
  }

  /// Among which titles, and by which words, [item] is looked for by its name, or null
  /// where it isn't.
  static ({TmdbKind kind, String name})? _askedAs(MultimediaItem item) {
    final kind = switch (item.contentType) {
      MultimediaContentType.movie => TmdbKind.movie,
      MultimediaContentType.series ||
      MultimediaContentType.anime => TmdbKind.tv,
      MultimediaContentType.livestream || MultimediaContentType.other => null,
    };
    if (kind == null || !_hasOwnName(item)) return null;
    final isFilm = kind == TmdbKind.movie;
    if (!isFilm && !_isWholeShow(item)) return null;
    final name = bareNameOf(item.title, isFilm: isFilm);
    return name.isEmpty ? null : (kind: kind, name: name);
  }

  Future<({TitleIds ids, bool isJapaneseFilm})?> _byName(
    MultimediaItem item,
    CallScope scope,
  ) async {
    final askedAs = _askedAs(item);
    if (askedAs == null) return null;
    final (:kind, :name) = askedAs;
    final isFilm = kind == TmdbKind.movie;
    final asked = (kind, item.title, item.year);
    if (_named.has(asked)) return _named[asked];

    final page = await withScopeToken(
      scope,
      (token) => _tmdb().search(name, cancelToken: token),
    );
    final title = sameTitleIn(
      page.items,
      name: item.title,
      year: item.year,
      kind: kind,
      isAll: !page.hasMore,
    );
    if (title == null) return _named[asked] = null;
    final details = await withScopeToken(
      scope,
      (token) => _tmdb().details(kind, title.id, cancelToken: token),
    );
    return _named[asked] = (
      ids: TitleIds(tmdbId: title.id, imdbId: details.imdbId),
      isJapaneseFilm: isFilm && title.originalLanguage == 'ja',
    );
  }

  /// Whether [item]'s name is its own, and no channel's: a Stremio channel's
  /// list of videos is a series to the app too, and a show of its name would go
  /// to the trackers with every play.
  static bool _hasOwnName(MultimediaItem item) => switch (item.addonType) {
    null => true,
    final type => stremioNameIsATitles(
      type,
      hasNumber: (item.episodes ?? const <Episode>[]).any(
        (episode) => stremioHasNumber(episode.season, episode.episode),
      ),
    ),
  };

  /// Whether [item]'s episodes are numbered as the whole show's are: it has
  /// some, and where its name says a season, they are in that one.
  static bool _isWholeShow(MultimediaItem item) {
    final episodes = item.episodes ?? const <Episode>[];
    if (episodes.isEmpty) return false;
    return switch (seasonIn(item.title)) {
      null => true,
      (season: final said?, part: null) => episodes.every(
        (episode) =>
            episode.season == said || (said == 1 && episode.season < 1),
      ),
      _ => false,
    };
  }

  Future<int?> _aniListIdOf(String? imdbId, {required bool isFilm}) async {
    final lookup = _anime();
    if (lookup == null || imdbId == null || imdbId.isEmpty) return null;
    // One id can be a series' for one site and a film's for another.
    final asked = (imdbId: imdbId, isFilm: isFilm);
    if (_aniList.has(asked)) return _aniList[asked];
    final id = await lookup(imdbId, isFilm: isFilm);
    // The lookup can't tell a title it doesn't know from one it couldn't ask for.
    return id == null ? null : _aniList[asked] = id;
  }
}

/// The last hundred answers, the oldest going first.
final class _Answers<K, V extends Object> {
  final LinkedHashMap<K, V?> _kept = LinkedHashMap();

  bool has(K asked) => _kept.containsKey(asked);

  V? operator [](K asked) => _kept[asked];

  void operator []=(K asked, V? answer) {
    _kept[asked] = answer;
    if (_kept.length > 100) _kept.remove(_kept.keys.first);
  }
}
