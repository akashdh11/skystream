/// What Search's status line counts (plan 3G, Ruling 3G-9; SRCH-11; plan 3I,
/// decision 8), from a query's sections in scope.
library;

import 'package:flutter/foundation.dart' show immutable;
import 'package:skystream/common/extensions/search_fan_out.dart'
    show SearchSection, SearchSectionStatus;

/// How many providers a query's scope asks, and how far they have come
/// (SRCH-11; plan 3I, decision 8). One that is in none of [answered], [failed]
/// and [atCheck] still searches.
///
/// A hand-written value (Ruling 2J-11): equal by its counts. Its [toString]
/// holds the counts alone.
@immutable
final class SearchSummary {
  const SearchSummary({
    required this.providers,
    required this.answered,
    this.failed = 0,
    this.atCheck = 0,
    this.more = false,
  });

  /// The sections in scope, one a provider.
  final int providers;

  /// Those of them that ended with an answer: with titles, whole or cut short,
  /// or with none.
  final int answered;

  /// Those that ended with nothing to go by: failed, or cut short with no
  /// titles. Their chip says "failed".
  final int failed;

  /// Those without titles whose site is being checked, or needs the person:
  /// they have neither answered nor failed until that check is over.
  final int atCheck;

  /// Whether a plugin still loads whose providers may be in scope too, so that
  /// [providers] isn't their last number.
  final bool more;

  /// Whether the search has ended: no provider searches, none waits at a
  /// site's check, and none may still come.
  bool get ended => !more && answered + failed == providers;

  /// Whether every provider answered, and none may still come.
  bool get allAnswered => !more && answered == providers;

  @override
  bool operator ==(Object other) =>
      other is SearchSummary &&
      other.providers == providers &&
      other.answered == answered &&
      other.failed == failed &&
      other.atCheck == atCheck &&
      other.more == more;

  @override
  int get hashCode => Object.hash(providers, answered, failed, atCheck, more);

  @override
  String toString() =>
      'SearchSummary(providers: $providers, answered: $answered, '
      'failed: $failed, atCheck: $atCheck${more ? ', more' : ''})';
}

/// The summary of [inScope], a query's sections in scope: each a provider. A
/// section whose provider's id is in [atCheck] waits at its site's check,
/// however it stands (`SearchViewState.atCheck`). With [more] a plugin still
/// loads that may bring others.
SearchSummary searchSummaryOf(
  List<SearchSection> inScope, {
  Set<String> atCheck = const {},
  bool more = false,
}) {
  var answered = 0;
  var failed = 0;
  var checked = 0;
  for (final section in inScope) {
    if (atCheck.contains(section.provider.id)) {
      checked++;
      continue;
    }
    switch (section.status) {
      case SearchSectionStatus.searching:
        break;
      case SearchSectionStatus.results || SearchSectionStatus.none:
        answered++;
      case SearchSectionStatus.cutShort when section.hits.isNotEmpty:
        answered++;
      case SearchSectionStatus.cutShort || SearchSectionStatus.failed:
        failed++;
    }
  }
  return SearchSummary(
    providers: inScope.length,
    answered: answered,
    failed: failed,
    atCheck: checked,
    more: more,
  );
}
