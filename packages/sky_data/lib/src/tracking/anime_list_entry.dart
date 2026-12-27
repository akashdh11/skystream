/// An anime's entry on an account's MyAnimeList or AniList, and what watching
/// it changes there (plan 3F-19, moved here by 6E-4b).
///
/// Both sites overwrite what an entry said, and the app can't undo it. So both
/// services read the entry first, and this one rule says what they write.
library;

import 'package:sky_core/sky_core.dart'
    show Episode, MultimediaContentType, MultimediaItem;

/// Where an entry stands on a list, with AniList's word for it and
/// MyAnimeList's. One that is watched again is [watching], not [finished].
enum ListState {
  watching('CURRENT', 'watching'),
  planned('PLANNING', 'plan_to_watch'),
  onHold('PAUSED', 'on_hold'),
  dropped('DROPPED', 'dropped'),
  finished('COMPLETED', 'completed');

  const ListState(this.aniList, this.mal);

  final String aniList;
  final String mal;

  /// What AniList means by [word], or null when the app doesn't know it.
  static ListState? ofAniList(String word) => word == 'REPEATING'
      ? watching
      : values.where((state) => state.aniList == word).firstOrNull;

  /// What MyAnimeList means by [word], and by `is_rewatching` beside it, or
  /// null when the app doesn't know it.
  static ListState? ofMal(String word, {required bool rewatching}) {
    final state = values.where((state) => state.mal == word).firstOrNull;
    return state == finished && rewatching ? watching : state;
  }
}

/// The number a list knows [episode] of [item] by: null for a film, which has
/// none, and 0 for an episode that brings none.
int? listNumberOf(MultimediaItem item, Episode? episode) =>
    item.contentType == MultimediaContentType.movie
    ? null
    : episode?.episode ?? 0;

/// What to write to an entry: where it stands, how much of it was watched, or
/// both.
typedef ListChange = ({ListState? state, int? watched});

/// What a site says of an anime and of the account's entry for it.
class AnimeListEntry {
  const AnimeListEntry({this.episodes, this.state, this.watched = 0});

  /// How many episodes the entry has, or null where the site doesn't know.
  final int? episodes;

  /// Where it stands, or null when it isn't on the list.
  final ListState? state;

  /// How many episodes the list has as watched.
  final int watched;

  /// What watching episode [number] to its end writes, or a film, which has
  /// none: null when there is nothing to write.
  ///
  /// A finished entry stays as it is. A film finishes an entry of one episode
  /// alone: a source may call a series a film, as an extension's title with no
  /// type is one, and the first of its episodes would finish it whole. An
  /// episode's number is written over a lower one only, and not above a known
  /// count: it isn't an episode of this entry then. A new entry becomes
  /// "watching" with it: a mark may come without its start, and neither site
  /// says what a number alone would make.
  ListChange? afterWatching(int? number) {
    if (state == ListState.finished) return null;
    if (number == null) {
      return episodes == 1 ? (state: ListState.finished, watched: null) : null;
    }
    if (number <= watched || _isBeyond(number)) return null;
    return (state: state == null ? ListState.watching : null, watched: number);
  }

  /// What starting episode [number], or a film, writes: "watching" where the
  /// entry is new, planned, on hold or dropped, else null.
  ///
  /// With a looked-up id, the first season's, the number has to be one the
  /// entry can have: Attack on Titan numbered straight through has episode 26,
  /// and its first entry ends at 25. The title's own id ([ownId]) names its
  /// season whatever the number says.
  ListChange? afterStarting(int? number, {required bool ownId}) {
    if (state == ListState.watching || state == ListState.finished) return null;
    if (!ownId && number != null && _isBeyond(number)) return null;
    return (state: ListState.watching, watched: null);
  }

  bool _isBeyond(int number) {
    final episodes = this.episodes;
    return episodes != null && number > episodes;
  }
}
