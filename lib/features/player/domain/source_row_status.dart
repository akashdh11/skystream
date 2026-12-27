/// What one row of a source list says about its source: two facts, shown
/// side by side and never merged.
///
/// [SourceReachability] is what the reachability check found before anything
/// was opened. [SourcePlayState] is what happened when the source was played.
/// Merging them - playing winning - made the row being opened stop saying it
/// was reachable, so it read as less proven than the rows beneath it that had
/// passed the same check.
///
/// The startup screen and the in-player Sources panel both render rows from
/// these, so the same source can never read two ways in two places.
library;

import 'package:sky_core/sky_core.dart';

import 'source_facts.dart' show sourceFactsOf;
import 'stream_resolver.dart';

enum SourceReachability {
  /// The reachability check is out for it.
  checking,

  /// The check got an answer from it.
  reachable,

  /// The check got an answer, from a server that ignores byte ranges: it
  /// plays, but only from its start.
  unseekable,

  /// The check got no answer from it.
  unreachable,

  /// Its server told the check that there is nothing at this address.
  gone,

  /// The check got an answer, and it was a web page rather than anything to
  /// play.
  notVideo,

  /// Nobody has asked: the check only looks at the top few sources, and
  /// cannot look at a torrent or a local file at all. Not "unknown", which
  /// would read as a verdict.
  notChecked,
}

enum SourcePlayState {
  /// Not opened this resolve.
  untried,

  /// Handed to the engine, no picture yet.
  opening,

  /// On screen now.
  playing,

  /// Opened this resolve and would not play, or stopped.
  failed,
}

/// The provider [stream] names, or null when it names none.
///
/// `Unknown` is [StreamResult]'s placeholder for a source whose plugin named
/// no provider - every JS plugin's stream is one - and not a provider's name.
/// Shown, it put "Unknown ·" in front of every startup row and an "Unknown"
/// line under every Sources row.
String? sourceProvider(StreamResult stream) {
  final provider = stream.providerName.trim();
  if (provider.isEmpty || provider == 'Unknown') return null;
  return provider;
}

/// The longest name that a line with two of them has room for.
const int _shortName = 32;

/// Two sources in one sentence, each by a short name that the other hasn't: who
/// found it, or else its label, or else its site.
(String, String) namesThatDiffer(StreamResult one, StreamResult other) {
  final labels = (sourceFactsOf(one).title, sourceFactsOf(other).title);
  final sites = (Uri.tryParse(one.url), Uri.tryParse(other.url));
  return switch ((sourceProvider(one), sourceProvider(other))) {
    (final a?, final b?) when a != b => (a, b),
    _
        when labels.$1 != labels.$2 &&
            labels.$1.length <= _shortName &&
            labels.$2.length <= _shortName =>
      labels,
    _ => switch (sites) {
      (Uri(host: final a), Uri(host: final b))
          when a != b && a.isNotEmpty && b.isNotEmpty =>
        (a, b),
      _ => labels,
    },
  };
}

/// The plugin's own label for [stream], and the provider's name where it gave
/// none.
String _labelOf(StreamResult stream) => stream.source.trim().isEmpty
    ? sourceProvider(stream) ?? stream.source
    : stream.source;

/// [stream] in one line: its label, and its provider where that doesn't say it.
/// The label comes first, since it tells two files of one provider apart, and a
/// line is cut at its end.
String sourceRowLabel(StreamResult stream) {
  final name = _labelOf(stream);
  final provider = sourceProvider(stream);
  return provider == null || name.contains(provider)
      ? name
      : '$name · $provider';
}

/// What is known about reaching [stream]: the [probe] outcome the check
/// reported, unless [hasPlayed] - it has shown a picture this resolve, which
/// is stronger evidence than any request about it.
SourceReachability sourceReachabilityOf(
  StreamResult stream,
  ProbeOutcome? probe, {
  bool hasPlayed = false,
}) {
  // A source on screen was reached, whatever the probe said - or could not
  // say. Otherwise a playing torrent read "not checked", and a slow host the
  // probe gave up on read "unreachable" under its own picture. Reaching it
  // proves nothing about seeking, though, which is what a viewer wonders
  // about while it plays.
  if (hasPlayed) {
    return probe == ProbeOutcome.unseekable
        ? SourceReachability.unseekable
        : SourceReachability.reachable;
  }
  // The probe passes these without asking, so its pass says nothing.
  if (isUncheckableSource(stream)) return SourceReachability.notChecked;
  return switch (probe) {
    null => SourceReachability.notChecked,
    ProbeOutcome.trying => SourceReachability.checking,
    ProbeOutcome.healthy => SourceReachability.reachable,
    ProbeOutcome.unseekable => SourceReachability.unseekable,
    ProbeOutcome.unhealthy => SourceReachability.unreachable,
    ProbeOutcome.gone => SourceReachability.gone,
    ProbeOutcome.notVideo => SourceReachability.notVideo,
  };
}

/// What playing a source has come to.
///
/// [isCurrent] names the source the player is on, and [hasPicture] whether
/// that attempt has produced a frame. Pass false for [isCurrent] when nothing
/// is being played, such as once every source has failed. [failed] is this
/// session's record of the source not playing.
SourcePlayState sourcePlayStateOf({
  required bool isCurrent,
  required bool hasPicture,
  required bool failed,
}) {
  // Ahead of [failed]: a source picked again is being tried again.
  if (isCurrent) {
    return hasPicture ? SourcePlayState.playing : SourcePlayState.opening;
  }
  return failed ? SourcePlayState.failed : SourcePlayState.untried;
}
