/// Where a title picks up again. The player starts there, and a title's page
/// says so on its button, so both ask the same rule.
library;

/// Shorter than this, and there is nothing worth resuming. A length this small
/// usually means that the player doesn't know the real one yet.
const Duration kMinResumableDuration = Duration(seconds: 30);

/// Before this part of the whole, a title has only been looked into: it isn't in
/// Continue watching for that, and starts from its beginning the next time (the
/// owner, 29 December 2026).
const double kMinResumeFraction = 0.02;

/// From this part of the whole on, a title is finished: it leaves Continue
/// watching, or that goes on to the next episode, it has its tick, and every
/// service somebody is signed in to hears that it was watched. One line for all of
/// them (the owner, 29 December 2026).
const double kCompletedFraction = 0.85;

/// From this part of the whole on, a finished title has nothing left to see, and
/// starts over. Between [kCompletedFraction] and this it keeps its place: whoever
/// leaves a film for the night with a quarter of an hour to go is done with it
/// for every list, and goes on there all the same.
const double kStartsOverFraction = 0.95;

/// Whoever goes back to before this part of a title that was finished an earlier
/// day watches it again. Behind it they only look at something once more on their
/// way to its last minutes, and it stays finished.
const double kWatchedAgainFraction = 0.5;

/// From this part of the whole on, known closing credits end a title where they
/// begin. What is called credits earlier than that is something else.
const double kCreditsFraction = 0.80;

/// Whether whoever leaves a title at [position] has seen it: it is finished there
/// ([kCompletedFraction]), or its closing credits have begun. [credits] are the
/// places where those start, as far as anybody knows.
bool isSeenAt(
  Duration position, {
  required Duration duration,
  Iterable<Duration> credits = const [],
}) =>
    duration > Duration.zero && position >= duration * kCompletedFraction ||
    isInCredits(position, duration: duration, credits: credits);

/// Whether [position] is in the closing credits of a title, which start at one of
/// [credits]: there is nothing left to go on with.
bool isInCredits(
  Duration position, {
  required Duration duration,
  required Iterable<Duration> credits,
}) =>
    duration > Duration.zero &&
    credits.any(
      (start) => start >= duration * kCreditsFraction && position >= start,
    );

/// The place to store for whoever is done with a title at [position]: one that
/// says by itself that it is finished and starts over, to all who go by the place
/// alone. That is [kStartsOverFraction] of it, up to a whole millisecond, which is
/// what a store cuts it to.
Duration placeOnceSeen(Duration position, {required Duration duration}) {
  final line = Duration(
    milliseconds: (duration.inMilliseconds * kStartsOverFraction).ceil(),
  );
  return line > position ? line : position;
}

/// Where playback of a title picks up again, or null when it starts over:
/// a live stream, one too short, one only looked into or one with nothing left to
/// see ([kStartsOverFraction]).
Duration? resumablePosition({
  required Duration position,
  required Duration duration,
  bool live = false,
}) {
  if (live || duration < kMinResumableDuration) return null;
  final part = position.inMicroseconds / duration.inMicroseconds;
  if (part < kMinResumeFraction || part >= kStartsOverFraction) return null;
  return position;
}
