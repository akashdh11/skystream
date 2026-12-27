/// Why an AniList or ani.zip call failed: one of five kinds, as a person is
/// told of them (plan 3A, Ruling 3A-6).
///
/// They are `TmdbFailure`'s kinds without `noKey`, since AniList asks for no
/// key. A failure holds its kind and, for [AniListRateLimited], the wait asked
/// for, and nothing else: no address, query, status text or body. A cancel is
/// no failure a person is shown, and is `MetadataCancelled`, not one of these.
sealed class AniListFailure implements Exception {
  const AniListFailure();

  /// The kind, as a word: `refused`, `rateLimited`, `offline`, `notFound` or
  /// `unreadable`.
  String get kind;

  @override
  String toString() => 'AniListFailure($kind)';
}

/// AniList or ani.zip refused the request: a 401, or a 403 that is no bot
/// check.
final class AniListRefused extends AniListFailure {
  const AniListRefused();

  @override
  String get kind => 'refused';
}

/// AniList or ani.zip asked for fewer requests: a 429 that sky_net's retries
/// did not see through, or a turn the client's gate, held by an earlier 429,
/// could not give in time (Ruling 3A-19).
final class AniListRateLimited extends AniListFailure {
  const AniListRateLimited({this.retryAfter});

  /// The wait asked for, or null when none was named.
  final Duration? retryAfter;

  @override
  String get kind => 'rateLimited';
}

/// No answer came: no network, a timeout, a body cut short, a refused
/// certificate, a bot check, or a 5xx after sky_net's retries. Nothing of
/// AniList's or ani.zip's is kept on disk to stand in.
final class AniListOffline extends AniListFailure {
  const AniListOffline();

  @override
  String get kind => 'offline';
}

/// AniList has no such title: a null `Media`, or a 404 (Ruling 3A-22). ani.zip
/// with no mapping for a title is no failure: its 404 is an empty mapping
/// (Ruling 3A-23).
final class AniListNotFound extends AniListFailure {
  const AniListNotFound();

  @override
  String get kind => 'notFound';
}

/// An answer came that could not be read: another status, or an answer of the
/// wrong shape, one with no data or whose list is no list (Ruling 3A-22).
final class AniListUnreadable extends AniListFailure {
  const AniListUnreadable();

  @override
  String get kind => 'unreadable';
}
