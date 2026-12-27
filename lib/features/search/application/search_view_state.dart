/// What the Search tab shows (plan 2J, Rulings 2J-5 and 2J-6; plan 3G, Ruling
/// 3G-9).
library;

import 'package:flutter/foundation.dart' show immutable, listEquals, setEquals;
import 'package:skystream/common/extensions/search_fan_out.dart'
    show SearchSection;
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableProvider;
import 'package:skystream/common/search/search_checks.dart' show SearchCheck;
import 'package:skystream/common/search/search_choice.dart';
import 'package:skystream/common/search/search_summary.dart';

/// Where the Search tab stands (R3-62).
enum SearchPhase {
  /// No query yet: the tab invites one.
  idle,

  /// A query runs: a section in scope still searches, or the providers to
  /// search have not been listed yet.
  searching,

  /// A query ran, and a section in scope has results.
  done,

  /// A query ran, and every section in scope answered none: with no section
  /// in scope, nothing was asked, and none was found.
  none,

  /// A query ran with no results, and a section in scope failed or was cut
  /// short, a mix with none included.
  failed,

  /// A query ran with no results, and the device has no connection, whatever
  /// the sections in scope say (plan 3I, decision 22).
  offline,

  /// Nothing to search, and nothing the person switched off would change that:
  /// no extension is installed, none that is on can be searched, or Nuvio's is
  /// on with no TMDB key and no other. And the query has no section.
  noExtensions,

  /// Nothing to search, since the person switched off what could be searched,
  /// and the query has no section.
  allOff,

  /// This launch leaves extensions out (safe start).
  safeStart,
}

/// The Search tab's state: the query submitted, where the tab stands, the
/// query's sections in scope and those that stand, their summary and check
/// rows, the field's panel, and the entries a scope can name.
///
/// A hand-written value (Ruling 2J-11): equal by every field, its lists by
/// `listEquals`, [away] and [atCheck] by `setEquals`, so a widget that watches
/// it sees an unchanged state as unchanged (Ruling 2J-23, M16). Its [toString]
/// holds counts alone: no query, title, host or address.
@immutable
final class SearchViewState {
  const SearchViewState({
    this.query = '',
    this.phase = SearchPhase.idle,
    this.sections = const [],
    this.away = const {},
    this.choice = const SearchChoice(),
    this.offersLive = false,
    this.generation = 0,
    this.shown = const [],
    this.summary = const SearchSummary(providers: 0, answered: 0),
    this.checks = const [],
    this.checksOpen = false,
    this.atCheck = const {},
    this.panel = const SearchPanelState(),
    this.providers = const [],
  });

  /// The query submitted, trimmed, or empty before the first.
  final String query;

  /// Where the tab stands.
  final SearchPhase phase;

  /// The query's sections in scope, one per provider, in source order: the
  /// chips. One that ended without titles while a site of its is still being
  /// checked reads as searching, since the check may bring them (plan 3I,
  /// decision 9).
  final List<SearchSection> sections;

  /// The ids of the sections in scope failed or cut short whose provider is
  /// away (Ruling 3G-62): gone from the view, or not ready in it (loading, or
  /// failed to load). Running one again would ask nothing, so its chip offers
  /// no Retry.
  final Set<String> away;

  /// What the person chose, or what is left of it among the providers: what the
  /// query is asked of, and the next one (Rulings 3G-118, amended, and 3G-127;
  /// plan 3I, decisions 2 to 4).
  final SearchChoice choice;

  /// Whether there is a choice between Movies & Shows and Live TV: providers of
  /// both sorts are listed, or were until some of them began to load again.
  final bool offersLive;

  /// The last submit's or clear's number, from the holder's counter that only
  /// grows: 0 before the first (`SearchResultsState.generation`).
  final int generation;

  /// The sections in scope that stand (R3-3): searching, with results, or cut
  /// short with hits. Those that have titles, or had them and are asked again,
  /// come first, in the order they came in; the others follow in source order
  /// (plan 3I, decision 6).
  final List<SearchSection> shown;

  /// How many sections are in scope, and how far they have come (SRCH-11;
  /// plan 3I, decision 8).
  final SearchSummary summary;

  /// The query's check rows, a row a site whose bot check a provider in the
  /// scope met, in the order they are shown (Rulings 3G-8 and 3G-52; plan 3I,
  /// decisions 12 to 14).
  final List<SearchCheck> checks;

  /// Whether the check rows are open: the query's own, closed at first.
  final bool checksOpen;

  /// The ids of the sections in scope without titles whose site is being
  /// checked, or needs the person (plan 3I, decision 9): their chip says
  /// "site check", and offers no Retry.
  final Set<String> atCheck;

  /// The field's panel: its text, recents and suggestions.
  final SearchPanelState panel;

  /// The entries a scope can name, in source order: the view's, Nuvio's left
  /// out while TMDB has no key. The bar and the picker read them as they are.
  final List<SearchableProvider> providers;

  /// Whether the query's last answer is in: done, none, failed or offline.
  bool get settled => switch (phase) {
    SearchPhase.done ||
    SearchPhase.none ||
    SearchPhase.failed ||
    SearchPhase.offline => true,
    SearchPhase.idle ||
    SearchPhase.searching ||
    SearchPhase.noExtensions ||
    SearchPhase.allOff ||
    SearchPhase.safeStart => false,
  };

  /// Whether the query ended with nothing found while the site of a section in
  /// scope needs the person ([atCheck]). Its titles may come once the check is
  /// done, so the page waits: it says neither that there are none nor that
  /// Search failed.
  bool get waitsForCheck =>
      atCheck.isNotEmpty &&
      (phase == SearchPhase.none || phase == SearchPhase.failed);

  /// The section keyed [id] in scope, or null when the query has none: a
  /// walk of the sections, which number in the tens.
  SearchSection? sectionOf(String id) {
    for (final section in sections) {
      if (section.provider.id == id) return section;
    }
    return null;
  }

  @override
  bool operator ==(Object other) =>
      other is SearchViewState &&
      other.query == query &&
      other.phase == phase &&
      listEquals(other.sections, sections) &&
      setEquals(other.away, away) &&
      other.choice == choice &&
      other.offersLive == offersLive &&
      other.generation == generation &&
      listEquals(other.shown, shown) &&
      other.summary == summary &&
      listEquals(other.checks, checks) &&
      other.checksOpen == checksOpen &&
      setEquals(other.atCheck, atCheck) &&
      other.panel == panel &&
      listEquals(other.providers, providers);

  @override
  int get hashCode => Object.hash(
    query,
    phase,
    Object.hashAll(sections),
    Object.hashAllUnordered(away),
    choice,
    offersLive,
    generation,
    Object.hashAll(shown),
    summary,
    Object.hashAll(checks),
    checksOpen,
    Object.hashAllUnordered(atCheck),
    panel,
    Object.hashAll(providers),
  );

  @override
  String toString() {
    var hits = 0;
    for (final section in sections) {
      hits += section.hits.length;
    }
    return 'SearchViewState(${phase.name}, generation: $generation, '
        'live: ${choice.live}, only: ${choice.only != null}, '
        'sections: ${sections.length}, '
        'shown: ${shown.length}, hits: $hits, away: ${away.length}, '
        'checks: ${checks.length}, providers: ${providers.length}, $panel)';
  }
}

/// The field's panel (plan 3G, Ruling 3G-9): the field's text, the recents
/// that match it, and the suggestions for it.
///
/// A hand-written value (Ruling 2J-11): equal by every field, its lists by
/// `listEquals`. Its [toString] holds counts alone: no text, recent or
/// suggestion.
@immutable
final class SearchPanelState {
  const SearchPanelState({
    this.text = '',
    this.recents = const [],
    this.suggestions = const [],
  });

  /// The field's text, as the screen last told it.
  final String text;

  /// The recent queries that match [text], newest first: at most 10 for an
  /// empty field, 4 while typing.
  final List<String> recents;

  /// The suggestions for [text], none a shown recent's repeat.
  final List<String> suggestions;

  @override
  bool operator ==(Object other) =>
      other is SearchPanelState &&
      other.text == text &&
      listEquals(other.recents, recents) &&
      listEquals(other.suggestions, suggestions);

  @override
  int get hashCode =>
      Object.hash(text, Object.hashAll(recents), Object.hashAll(suggestions));

  @override
  String toString() =>
      'SearchPanelState(recents: ${recents.length}, '
      'suggestions: ${suggestions.length})';
}
