import '../entity/tmdb_kind.dart';
import 'title_target.dart';

/// A TMDB item's `MultimediaItem.source`, as `'addon'` is a Stremio item's
/// (D2; Ruling 3K-3). With the row's key, it tells a history row's kind from
/// two fields, never from the shape of an address a plugin chose.
///
/// Rows keep this form: the player stores the item's source in its history
/// row, so a change to it needs a migration. A TMDB item has no provider
/// stamp, so the player writes `'Unknown'` as its provider.
const String kTmdbItemSource = 'tmdb';

/// A TMDB title's history key (D2; Ruling 3K-3): `tmdb:movie:<id>` for a
/// film and `tmdb:tv:<id>` for a series, the id in decimal.
///
/// It is the loaded item's `url`, which the player writes as the title's
/// history row's key, and bookmarks and progress reads key the title by it.
/// Rows keep this form: [parseTmdbKey] reads it back, and a change to it
/// needs a migration.
///
/// Throws a [RangeError] for an [id] outside 1 to 999,999,999, which no key
/// holds.
String tmdbTitleKey(TmdbKind kind, int id) {
  RangeError.checkValueInInterval(id, _minId, _maxId, 'id');
  return 'tmdb:${kind.name}:$id';
}

/// A TMDB episode's history key (D2; Ruling 3K-3):
/// `tmdb:tv:<tvId>:<season>:<episode>`, each number in decimal.
///
/// It is the episode's `url`, which the player writes as the episode's row's
/// key and as its title row's `lastEpisodeUrl`. Rows keep this form:
/// [parseTmdbKey] reads it back, and a change to it needs a migration.
///
/// Throws a [RangeError] for a [tvId] outside 1 to 999,999,999, or a
/// [season] or an [episode] outside 0 to 99,999, which no key holds. Season
/// 0 is TMDB's specials.
String tmdbEpisodeKey(int tvId, int season, int episode) {
  RangeError.checkValueInInterval(tvId, _minId, _maxId, 'tvId');
  RangeError.checkValueInInterval(season, 0, _maxNumber, 'season');
  RangeError.checkValueInInterval(episode, 0, _maxNumber, 'episode');
  return 'tmdb:tv:$tvId:$season:$episode';
}

/// What a TMDB history key names, or null when [key] is none (D2;
/// Ruling 3K-3): a title, its season and episode null, or a series' episode.
///
/// Rows keep this form, so it reads exactly what [tmdbTitleKey] and
/// [tmdbEpisodeKey] write and no other spelling: no sign, no leading zero,
/// no space, no other case, no number past the writers' ranges, and no
/// film's episode. So each title has one key, and no key names another
/// title.
({TmdbKind kind, int id, int? season, int? episode})? parseTmdbKey(String key) {
  if (_titleKey.firstMatch(key) case final title?) {
    return (
      kind: TmdbKind.values.byName(title[1]!),
      id: int.parse(title[2]!),
      season: null,
      episode: null,
    );
  }
  if (_episodeKey.firstMatch(key) case final episode?) {
    return (
      kind: TmdbKind.tv,
      id: int.parse(episode[1]!),
      season: int.parse(episode[2]!),
      episode: int.parse(episode[3]!),
    );
  }
  return null;
}

/// [target]'s history key when the target alone holds it, else null (D2;
/// Ruling 3K-3):
/// - a provider title: null, since its key is its details address, which
///   comes with its load;
/// - a Stremio title: its meta [StremioTitle.id] as the page asks for it,
///   which is the loaded item's `url` when the add-on answers with that id:
///   the runtime takes the first meta found, without checking its id;
/// - a TMDB title: [tmdbTitleKey] of its kind and id, the loaded item's
///   `url`, or null for an id outside 1 to 999,999,999, which no key holds:
///   it never throws;
/// - an AniList title: null, since its key is the TMDB title its load opens
///   once TMDB confirms the link, which only that checked load knows (Ruling
///   3K-9).
///
/// It is the key bookmarks and progress reads key the title by. The player
/// writes the title's history row under the loaded item's `url`, which is
/// this key, a Stremio title's only while its add-on answers with the id
/// asked. Rows keep this form, so a target finds the rows its plays wrote.
/// Each kind's arm comes with that kind, and the switch has no default, so a
/// new kind does not compile without its arm.
String? titleKeyOf(TitleTarget target) => switch (target) {
  ProviderTitle() => null,
  StremioTitle(:final id) => id,
  TmdbTitle(:final kind, :final id) =>
    id < _minId || id > _maxId ? null : tmdbTitleKey(kind, id),
  AniListTitle() => null,
};

/// The ids a key holds: positive, at most nine digits.
const int _minId = 1;
const int _maxId = 999999999;

/// The largest season or episode a key holds: five digits. The smallest is
/// 0.
const int _maxNumber = 99999;

/// A title's key: `tmdb:<movie|tv>:<id>`.
final RegExp _titleKey = RegExp(r'^tmdb:(movie|tv):([1-9][0-9]{0,8})$');

/// An episode's key: `tmdb:tv:<id>:<season>:<episode>`.
final RegExp _episodeKey = RegExp(
  r'^tmdb:tv:([1-9][0-9]{0,8}):(0|[1-9][0-9]{0,4}):(0|[1-9][0-9]{0,4})$',
);
