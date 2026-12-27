/// When the next episode's links are asked for, while this one still plays.
library;

/// The share of an episode after which they are asked for the first time. Many
/// viewers go on to the next one before the end of this one.
const double kNextLinksShare = 0.8;

/// How long before an episode's end they are asked for once more. A slow source
/// takes 25 s, and the up-next card comes 15 s before the end.
const Duration kNextLinksLead = Duration(minutes: 2);

/// How long before the closing credits that is, where it is known when they
/// begin: most people skip them.
const Duration kNextLinksOutroLead = Duration(seconds: 45);

/// How long the links that were given then are used. Many are good for a while
/// only.
const Duration kNextLinksLast = Duration(minutes: 10);

/// Links that are younger than this shortly before the change aren't asked for
/// once more: an extension answers one call at a time.
const Duration kNextLinksNew = Duration(minutes: 2);

/// The place in an episode of [length] from which on the next one's links are
/// asked for the first time: after [kNextLinksShare] of it, or at
/// [nextLinksAgainFrom] where that is sooner.
///
/// Not from the start on, for whoever stops in the middle has no use for them.
Duration nextLinksFrom(Duration length, {Duration? outro}) {
  final again = nextLinksAgainFrom(length, outro: outro);
  final share = length * kNextLinksShare;
  return share < again ? share : again;
}

/// The place from which on they are asked for once more, for links go bad: two
/// minutes before the end of the episode, in a short one its last tenth, and in
/// any case before its closing credits, which begin at [outro].
Duration nextLinksAgainFrom(Duration length, {Duration? outro}) {
  final lead = length - kNextLinksLead;
  final share = length * 0.9;
  final late = lead > share ? lead : share;
  if (outro == null) return late;
  final beforeCredits = outro - kNextLinksOutroLead;
  return beforeCredits < late ? beforeCredits : late;
}
