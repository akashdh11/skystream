/// What the hub asks the Nuvio runtime of one scraper: where it stands
/// (6G-R3, 6G-R4), and what a person's test of it gave (6G-R2).
///
/// Neither says anything of a link but how many there are and the best
/// height, and a failure is read by its own redacted message.
library;

import 'dart:math' as math;

import 'package:meta/meta.dart';

import '../model/extension_failure.dart';
import 'nuvio_models.dart';

/// Where a registered scraper stands (`NuvioRuntime.standingOf`), by its
/// repositories, the person's choices and this platform. Nuvio's own switch
/// isn't in it: while Nuvio is off, the scrapers' switches still work.
@immutable
sealed class NuvioStanding {
  const NuvioStanding();
}

/// It is on, and a search runs it while Nuvio is on.
final class NuvioStandsOn extends NuvioStanding {
  const NuvioStandsOn();

  @override
  String toString() => 'NuvioStandsOn()';
}

/// It is switched off, by the person or by its manifest.
final class NuvioStandsOff extends NuvioStanding {
  const NuvioStandsOff();

  @override
  String toString() => 'NuvioStandsOff()';
}

/// Its manifest leaves this platform out.
final class NuvioNotHere extends NuvioStanding {
  const NuvioNotHere();

  @override
  String toString() => 'NuvioNotHere()';
}

/// It is on, and yet no search runs it: its code file's name is that of
/// another scraper of its list but for the case, and that one came first
/// (Ruling 2H-16).
final class NuvioLeftOut extends NuvioStanding {
  const NuvioLeftOut(this.by);

  /// The one that came first.
  final NuvioScraper by;

  @override
  String toString() => 'NuvioLeftOut(${by.id.label})';
}

/// What a person's test of a scraper gave (`NuvioRuntime.test`).
@immutable
sealed class NuvioTestResult {
  const NuvioTestResult();
}

/// It gave links.
final class NuvioTestLinks extends NuvioTestResult {
  /// [count] links, the best of them [bestHeight] pixels high.
  const NuvioTestLinks(this.count, {this.bestHeight});

  /// How many, one address counted once.
  final int count;

  /// The best height a link is known to have; null when none is known.
  final int? bestHeight;

  @override
  String toString() => 'NuvioTestLinks($count, best: $bestHeight)';
}

/// It answered, with no link.
final class NuvioTestNone extends NuvioTestResult {
  const NuvioTestNone();

  @override
  String toString() => 'NuvioTestNone()';
}

/// It failed, or wasn't run because a password of its can't be read
/// ([ExtensionPasswordUnread]).
final class NuvioTestFailed extends NuvioTestResult {
  const NuvioTestFailed(this.failure);

  final ExtensionFailure failure;

  @override
  String toString() => 'NuvioTestFailed(${failure.kind})';
}

/// It can't be tested now, and wasn't run: Nuvio is off or not started, or the
/// scraper isn't registered, isn't for this device, or would find the code of
/// [beside].
final class NuvioTestOff extends NuvioTestResult {
  const NuvioTestOff({this.beside});

  /// The scraper of the same list whose code file has the same name but for
  /// the case; null when that isn't why.
  final NuvioScraper? beside;

  @override
  String toString() => 'NuvioTestOff(${beside?.id.label ?? ''})';
}

/// What a test that answered [streams] gave.
NuvioTestResult nuvioTestResultOf(List<NuvioStream> streams) {
  final addresses = <String>{};
  int? best;
  for (final stream in streams) {
    if (!addresses.add(stream.url)) continue;
    if (stream.facts.height case final height?) {
      best = math.max(best ?? 0, height);
    }
  }
  return addresses.isEmpty
      ? const NuvioTestNone()
      : NuvioTestLinks(addresses.length, bestHeight: best);
}
