/// The core loop's seventh case's own rules (plan 2K, Task 2K-16; Rulings
/// 2K-16, 2K-29 (1) and 2K-40 (1)), each pinned by a host test
/// (`test/integration_support/real_title_test.dart`), since no host test runs
/// the core loop:
/// - the title it plays and the plugin that serves it ([realTitleQuery],
///   [realTitlePick], [realTitlePlugin]): Internet Archive's row's in the
///   compatibility suite (`compatPinnedPlugins`);
/// - whether it runs on the fetched set ([realTitleSkip]), and the plugin's
///   entry in the set's listing ([realTitleListed]);
/// - which of a search's titles it opens ([titleIndexOf]);
/// - the open its first frame came after ([framedOpenAfter]), and the give-up
///   that ends its wait for that frame ([gaveUpAfter]);
/// - whether the title played ([playedThrough]), and what ended its play
///   early ([playFailureAfter]).
///
/// They find an open with `play_opens.dart`'s one search for it
/// ([lastOpenIndex]).
library;

import 'package:skystream/features/player/domain/qoe_log.dart'
    show QoeEvent, QoeEventKind;

import '../compat/compat_row.dart'
    show CompatFailed, CompatNotApplicable, CompatPassed, CompatSkipped;
import '../compat/compat_set.dart' show CompatSet;
import 'play_opens.dart' show lastOpenIndex;
import 'synthetic_set.dart' show CloudStreamListed;

/// The seventh case's title, and the plugin that serves it (Ruling 2K-16).
///
/// "His Girl Friday" alone searches loose words across the archive, whose
/// first result is an unrelated show, so the case searches with the year,
/// which lists the film, and opens the first title holding [realTitlePick]
/// (Ruling 2K-40 (1)), as the compatibility suite's Internet Archive row does.
const realTitleQuery = 'His Girl Friday 1940';
const realTitlePick = 'His Girl Friday';
const realTitlePlugin = 'InternetArchiveProvider';

/// Why the seventh case is skipped on [set], or null to run it: "COMPAT_SET
/// is empty" with no set; the set's problem when it can't be read; else
/// Internet Archive's fate (CompatSet.fateOf), by its reason: moved on,
/// gone from the listing, or not fetched.
String? realTitleSkip(CompatSet? set) {
  if (set == null) return 'COMPAT_SET is empty';
  final problem = set.problem;
  if (problem != null) return problem;
  return switch (set.fateOf(realTitlePlugin)) {
    null => null,
    CompatSkipped(:final reason) || CompatFailed(:final reason) => reason,
    CompatPassed() ||
    CompatNotApplicable() => throw StateError('a fate is a skip or a failure'),
  };
}

/// Internet Archive's entry in [set]'s listing, pinned or rebuilt: its
/// version, and its file at the set's address ([CompatSet.cloudStream]). A
/// [StateError] for a listing that lacks it, which [realTitleSkip] rules out
/// first.
CloudStreamListed realTitleListed(CompatSet set) => set.cloudStream.firstWhere(
  (listed) => listed.internalName == realTitlePlugin,
  orElse: () => throw StateError("the set's listing lacks $realTitlePlugin"),
);

/// The index of the first of [titles] that holds [name], ignoring case; -1
/// for none.
///
/// A title with an empty name, or one of spaces alone, is skipped, as the
/// compatibility suite's pick skips one (`titleToOpen`, Ruling 2K-40 (1)):
/// such a title is never given, even for an empty [name].
int titleIndexOf(List<String> titles, String name) {
  final wanted = name.toLowerCase();
  for (final (index, title) in titles.indexed) {
    if (title.trim().isEmpty) continue;
    if (title.toLowerCase().contains(wanted)) return index;
  }
  return -1;
}

/// Whether [events] show a play since their last open: a firstFrame after
/// it, and no error or gaveUp. False with no open. The case asks it once
/// the player has been up 10 s past the first frame (Ruling 2K-16).
bool playedThrough(List<QoeEvent> events) {
  final open = lastOpenIndex(events);
  if (open < 0) return false;
  return events
          .skip(open + 1)
          .any((event) => event.kind == QoeEventKind.firstFrame) &&
      playFailureAfter(events, events[open]) == null;
}

/// The first error or gaveUp in [events] after [open], one of theirs, the
/// opens after it included: what ends the seventh case's 10 s of play early,
/// [open] being the one its first frame came after, and the event its failure
/// names (Ruling 2K-16). Null with neither, and when [events] lack [open].
///
/// So a failover after a failure in the 10 s ends the play too, the failure's
/// error coming first, whether or not the next source then played.
QoeEvent? playFailureAfter(List<QoeEvent> events, QoeEvent open) {
  final at = events.indexWhere((event) => identical(event, open));
  if (at < 0) return null;
  for (final event in events.skip(at + 1)) {
    if (event.kind == QoeEventKind.error || event.kind == QoeEventKind.gaveUp) {
      return event;
    }
  }
  return null;
}

/// The open the title's first frame came after (Ruling 2K-56, M3): [events]'
/// last open, once a firstFrame follows it, when it is another than
/// [before], the last open before the play. Null with no open, while the last
/// open is [before], and while no firstFrame follows it.
///
/// [before] can be the last case's screen's, still the newest log as Play is
/// pressed, so only an open past it is the title's. A failover before the first
/// frame makes the next source's open the one framed.
QoeEvent? framedOpenAfter(List<QoeEvent> events, QoeEvent? before) {
  final open = _newOpen(events, before);
  if (open < 0) return null;
  final framed = events
      .skip(open + 1)
      .any((event) => event.kind == QoeEventKind.firstFrame);
  return framed ? events[open] : null;
}

/// The give-up that ends the seventh case's wait for its first frame (Ruling
/// 2K-56, M5): a gaveUp in [events] after their last open, when that open is
/// another than [before], as [framedOpenAfter] reads it. Null with none.
///
/// An error ends nothing: a failover may still recover it, and its open is
/// then the last.
QoeEvent? gaveUpAfter(List<QoeEvent> events, QoeEvent? before) {
  final open = _newOpen(events, before);
  if (open < 0) return null;
  for (final event in events.skip(open + 1)) {
    if (event.kind == QoeEventKind.gaveUp) return event;
  }
  return null;
}

/// The index of [events]' last open when it is another than [before]; else
/// -1, as with no open.
int _newOpen(List<QoeEvent> events, QoeEvent? before) {
  final open = lastOpenIndex(events);
  return open >= 0 && !identical(events[open], before) ? open : -1;
}
