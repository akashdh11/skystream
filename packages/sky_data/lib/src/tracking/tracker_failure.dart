/// Why a call to a tracker failed: Trakt, Simkl, MyAnimeList or AniList (plan
/// 6E, §3; Ruling 6E-R2).
///
/// A failure holds its kind and, for [TrackerRateLimited], the wait asked for,
/// and nothing else: no address, header, status text or body, so neither its
/// text nor a log of it can hold a token, an app's id or a title (Rulings 3H-9
/// and 6E-R17). A cancel is no failure a person is shown, and is
/// `MetadataCancelled`, not one of these.
sealed class TrackerFailure implements Exception {
  const TrackerFailure();

  /// The kind, as a word, for the log.
  String get kind;

  @override
  String toString() => 'TrackerFailure($kind)';
}

/// The sign-in is over, and only a new one helps. The service said so in the one
/// word that means it, `invalid_grant` from the address that renews; a status
/// alone never does (Ruling 6E-R2).
final class TrackerEnded extends TrackerFailure {
  const TrackerEnded();

  @override
  String get kind => 'ended';
}

/// The service doesn't know this build of the app or doesn't let it do this, a
/// 403 that is neither a bot check nor a web page; or the build has no id for it,
/// and then nothing was sent. It says nothing of the person's sign-in.
final class TrackerWrongApp extends TrackerFailure {
  const TrackerWrongApp();

  @override
  String get kind => 'wrongApp';
}

/// The service doesn't take the token: a 401. The session renews it once and asks again. A call
/// without a token is one too, and nothing was sent.
final class TrackerRefused extends TrackerFailure {
  const TrackerRefused();

  @override
  String get kind => 'refused';
}

/// A bot check answered, or a web page where data belongs, whatever its status:
/// something between the app and the service keeps them apart.
final class TrackerBlocked extends TrackerFailure {
  const TrackerBlocked();

  @override
  String get kind => 'blocked';
}

/// The service asks for fewer requests.
final class TrackerRateLimited extends TrackerFailure {
  const TrackerRateLimited({this.retryAfter});

  /// The wait it asked for, or null when it named none.
  final Duration? retryAfter;

  @override
  String get kind => 'rateLimited';
}

/// No answer came: no network, a timeout, a body cut short, a refused
/// certificate or a 5xx.
final class TrackerOffline extends TrackerFailure {
  const TrackerOffline();

  @override
  String get kind => 'offline';
}

/// The service has no such title or entry, or can't be told which one is meant,
/// and then nothing was sent.
final class TrackerNotFound extends TrackerFailure {
  const TrackerNotFound();

  @override
  String get kind => 'notFound';
}

/// The service has taken this already: a 409 after the end of a play. It is as
/// good as done (Ruling 6E-R16).
final class TrackerAlreadyThere extends TrackerFailure {
  const TrackerAlreadyThere();

  @override
  String get kind => 'alreadyThere';
}

/// An answer came that can't be read: another status, a redirect, which no
/// client follows, one that is too long, or one of another shape.
final class TrackerUnreadable extends TrackerFailure {
  const TrackerUnreadable();

  @override
  String get kind => 'unreadable';
}
