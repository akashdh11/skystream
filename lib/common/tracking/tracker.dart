/// The services a person can sign in at, and their sign-ins there, as the rest of
/// the app sees them (plan 6E, Rulings 6E-R1 to 6E-R4).
/// `tracker_sessions.dart` keeps them.
library;

import 'package:dio/dio.dart' show CancelToken;
import 'package:sky_data/sky_data.dart' show SimklAccess, TrackerTokens;

/// A service that somebody can sign in at. [TrackerSession] is their sign-in, whatever
/// the service is for.
sealed class SignInService {
  /// Its name in what the app keeps about it.
  String get storedName;

  /// Its name for people, the same in every language.
  String get title;
}

/// An account that knows of titles and nothing of plays (batch 2, part B): it is
/// told of no pause and of no episode, and asked for no place.
enum TitleAccount implements SignInService {
  /// The Movie Database's, with a watchlist and ratings.
  tmdb('tmdb', 'TMDB');

  const TitleAccount(this.storedName, this.title);

  @override
  final String storedName;

  @override
  final String title;
}

/// A service that keeps what somebody watched.
enum Tracker implements SignInService {
  trakt('trakt', 'Trakt'),
  simkl('simkl', 'Simkl'),
  myAnimeList('mal', 'MyAnimeList'),
  aniList('anilist', 'AniList');

  const Tracker(this.storedName, this.title);

  /// As v2 wrote it.
  @override
  final String storedName;

  @override
  final String title;
}

/// How somebody's sign-in at a service stands (Ruling 6E-R2).
enum TrackerAccount {
  /// Not known yet: the data layer isn't ready, or the app came from v2 and
  /// nobody has looked for a sign-in from there.
  unknown,

  /// Nobody is signed in.
  notConnected,

  /// Somebody is signed in.
  connected,

  /// Somebody is signed in, but the device's secure store won't hand out the
  /// token. It is [connected] again as soon as it does.
  stuck,

  /// The sign-in is over: the service said so, or the token is gone from the
  /// device. Only a new sign-in helps.
  ended,
}

/// What a request names itself with: a token, for one request.
final class TrackerAccess {
  /// The access that [token] gives.
  const TrackerAccess(this.token, {this.old = false});

  /// The token itself.
  final String token;

  /// Whether SkyStream's old app at Simkl issued it, which only its own id goes
  /// with. Never at the other services.
  final bool old;

  /// The same for Simkl's client.
  SimklAccess get simkl => SimklAccess(token, old: old);

  /// Never the token.
  @override
  String toString() => old ? 'TrackerAccess(old)' : 'TrackerAccess()';
}

/// Somebody's sign-in at one service, the only owner of its tokens in the app
/// (Ruling 6E-R1): it finds them, renews them in time, and hands them to
/// whoever asks the service something.
abstract interface class TrackerSession {
  /// How the sign-in stands. No secret is read for it.
  TrackerAccount get account;

  /// The number of this sign-in, another one after each sign-in and each
  /// sign-out. What was asked under an earlier number is somebody else's.
  int get signIn;

  /// Whose sign-in it is: the id the service has for the account, which stays
  /// when somebody renames themselves. Null while nobody knows it, as after each
  /// new sign-in, and where nobody is signed in. One that has ended keeps it.
  ///
  /// It names a person, so no log line, message or report ever holds it. [listen]
  /// says nothing of it: whoever asks for it with [learnOwner] hears.
  String? get owner;

  /// Learns the [owner], by [ask], which runs as in [call] and gives the id of
  /// the account its token is of. Two at once are one, the first.
  ///
  /// The owner is in place when [claim] is called with it, which marks what was
  /// kept without one as this owner's, and says whether the disk has that. Only
  /// then is the owner kept too, else it holds for this launch. The app must
  /// never be killed with an owner on the disk beside something that nobody owns
  /// there: that would go to the next one who signs in.
  ///
  /// It throws what [call] throws, also when somebody signs out or in again
  /// before the answer, which changes nothing then.
  Future<void> learnOwner(
    Future<String> Function(TrackerAccess access) ask, {
    required Future<bool> Function(String owner) claim,
  });

  /// Calls [changed] after each change of [account] or [signIn], until the
  /// function it gives back is called.
  void Function() listen(void Function() changed);

  /// Runs [send] with a token that is good as far as anybody knows, and gives
  /// back what it gives.
  ///
  /// - **Renewed in time:** ten minutes before its end. When the service doesn't
  ///   answer that, [send] gets the token there is, as long as it lasts.
  /// - **Refused:** once [send] throws `TrackerRefused` it runs a second time,
  ///   with the pair somebody renewed meanwhile or with one renewed now. A
  ///   sign-in that can't be renewed has ended then.
  /// - **One sign-in:** all of it goes out under the sign-in of the moment it
  ///   was called in, so put a read and the write that follows from it into one
  ///   call. Signed out or in again meanwhile, it throws `TrackerRefused`.
  ///
  /// It throws `TrackerRefused` when nobody is signed in, `TrackerEnded` when
  /// the sign-in is over, `TrackerOffline` when the device's store won't say,
  /// and otherwise what [send] throws. Only `TrackerEnded` ends a sign-in.
  ///
  /// [cancelToken] ends the caller's waiting for a token, with
  /// `MetadataCancelled`, and [send] isn't run any more. It never stops a
  /// renewal: once that is out, the old pair may be spent, and somebody has to
  /// take the new one. Give the same one to the request in [send].
  Future<T> call<T>(
    Future<T> Function(TrackerAccess access) send, {
    CancelToken? cancelToken,
  });

  /// Looks for a sign-in that came from v2 while [account] is unknown, and gives
  /// back what is known then. The first refusal of the device's store ends the
  /// looking for this launch, at every service whose sign-in would have to come
  /// out of it.
  ///
  /// [pressed] is somebody's press on the service's row: it asks the store all
  /// the same, and for the token of an account that is stuck too.
  Future<TrackerAccount> look({bool pressed = false});

  /// Keeps a new sign-in, instead of any there was. It is [account]'s once the
  /// device has it, which is when this completes. It throws when the device
  /// can't keep it: nobody is signed in then. A sign-out while it is being kept
  /// wins, and this completes all the same: look at [account] afterwards.
  Future<void> connected(TrackerTokens tokens);

  /// Has the service forget a sign-in that nobody wants any more and that was never
  /// [connected]. Nobody waits for it or hears what came of it, and nothing happens
  /// where the service has no way to end one.
  void giveBack(TrackerTokens tokens);

  /// Signs out: at once, whatever is on its way and whatever the store says.
  /// This completes when the device has forgotten the tokens, which a locked
  /// store can hold up for half a minute: don't let anybody wait for it. The
  /// service is told too, and nobody hears what came of that.
  Future<void> signOut();
}
