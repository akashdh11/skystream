/// Why a TMDB call failed: one of six kinds, as a person is told of them
/// (plan 3A, Ruling 3A-6; overview §4.3).
///
/// A failure holds its kind and, for [TmdbRateLimited], the wait asked for,
/// and nothing else: no address, query, status text or body, so neither its
/// text nor a log of it can hold the key (D1). A cancel is no failure a person
/// is shown, and is `MetadataCancelled`, not one of these.
sealed class TmdbFailure implements Exception {
  const TmdbFailure();

  /// The kind, as a word: `noKey`, `refused`, `rateLimited`, `offline`,
  /// `notFound` or `unreadable`.
  String get kind;

  @override
  String toString() => 'TmdbFailure($kind)';
}

/// There is no key to ask with. Nothing was sent, and nothing logged.
final class TmdbNoKey extends TmdbFailure {
  const TmdbNoKey();

  @override
  String get kind => 'noKey';
}

/// TMDB refused the key: a 401.
final class TmdbRefused extends TmdbFailure {
  const TmdbRefused();

  @override
  String get kind => 'refused';
}

/// TMDB asked for fewer requests: a 429 that sky_net's retries did not see
/// through, one whose `Retry-After` was longer than they wait or one still
/// there after them.
final class TmdbRateLimited extends TmdbFailure {
  const TmdbRateLimited({this.retryAfter});

  /// The wait TMDB asked for, or null when it named none.
  final Duration? retryAfter;

  @override
  String get kind => 'rateLimited';
}

/// No answer came: no network, a timeout, a body cut short, a refused
/// certificate, a bot check, or a 5xx after sky_net's retries, with no stored
/// answer to stand in; or a 403 that is no bot check, which is [TmdbBlocked],
/// a subtype of this one.
final class TmdbOffline extends TmdbFailure {
  const TmdbOffline();

  @override
  String get kind => 'offline';
}

/// TMDB answered a 403 that is no bot check: a network or a region refusing
/// TMDB, which refuses a key with a 401 (plan 3F, Rulings 3F-7 and 3F-35). It
/// is read as offline, as any [TmdbOffline] is, and an AniList title's load
/// reads it apart, opening the title from AniList's own details. Its kind is
/// its parent's, `offline`, and it holds nothing else.
final class TmdbBlocked extends TmdbOffline {
  const TmdbBlocked();
}

/// TMDB has no such title, season or list: a 404.
final class TmdbNotFound extends TmdbFailure {
  const TmdbNotFound();

  @override
  String get kind => 'notFound';
}

/// An answer came that could not be read: another status, or an answer of the
/// wrong shape, one that is no object or whose list is no list.
final class TmdbUnreadable extends TmdbFailure {
  const TmdbUnreadable();

  @override
  String get kind => 'unreadable';
}
