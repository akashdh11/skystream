// The search holder's state as a case gives it (plan 3I, Task 3I-7a), for what
// the fan-out makes too rarely to wait for, or never: a section that landed and
// runs again in its place, between others that show titles, or one cut short
// with some.
//
// Every provider, title and address is made up.
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show ProviderTitle;
import 'package:skystream/common/extensions/failure_reason.dart';
import 'package:skystream/common/extensions/search_fan_out.dart';
import 'package:skystream/common/extensions/search_sources.dart';
import 'package:skystream/common/extensions/searchable_providers.dart';
import 'package:skystream/common/search/search_checks.dart';
import 'package:skystream/common/search/search_results.dart';
import 'package:skystream/common/search/search_scope.dart';
import 'package:skystream/features/search/search.dart' show SearchScreen;

import '../../../support/search_fakes.dart' show onlyScopeOf;

/// The state [heldSearch] gives the holder.
final heldSearchState = NotifierProvider<HeldSearch, SearchResultsState>(
  HeldSearch.new,
);

final class HeldSearch extends Notifier<SearchResultsState> {
  @override
  SearchResultsState build() => const SearchResultsState();

  /// The holder's state from now on: [next].
  void give(SearchResultsState next) => state = next;
}

/// The holder's build made to give [heldSearchState]'s.
final Override heldSearch = searchResultsProvider.overrideWithBuild(
  (ref, _) => ref.watch(heldSearchState),
);

/// [entry]'s section standing at [status], with [hits] titles, landed as the
/// [landed]th.
SearchSection heldSection(
  SearchableProvider entry,
  SearchSectionStatus status, {
  int hits = 0,
  int? landed,
  FailureReason? failure,
}) => SearchSection(
  provider: entry,
  status: status,
  landed: landed,
  failure: failure,
  hits: [
    for (var index = 0; index < hits; index++)
      SearchHit(
        title: 'Dune ${entry.name} $index',
        target: ProviderTitle(
          entry.plugin,
          'https://site.test/${entry.plugin.id}/$index',
          provider: entry.provider,
          name: 'Dune ${entry.name} $index',
        ),
      ),
  ],
);

/// A section for each of [entries], landed in their order from 1 with [hits]
/// titles each, but for those that [changed] has another for, and those whose
/// places [again] has: they run again where they stand, with no title and no
/// stop.
List<SearchSection> landedSections(
  List<SearchableProvider> entries, {
  Set<int> again = const {},
  Map<SearchableProvider, SearchSection> changed = const {},
  int hits = 3,
}) => [
  for (final (index, entry) in entries.indexed)
    changed[entry] ??
        (again.contains(index)
            ? heldSection(
                entry,
                SearchSectionStatus.searching,
                landed: index + 1,
              )
            : heldSection(
                entry,
                SearchSectionStatus.results,
                hits: hits,
                landed: index + 1,
              )),
];

/// The query "dune" of the holder, its first, of [sections], of [only] alone
/// where it is given, with its [checks], closed unless [checksOpen]. The
/// sections with titles that say no number landed after the others, in the
/// order they are given.
SearchResultsState heldQuery(
  List<SearchSection> sections, {
  SearchableProvider? only,
  List<SearchCheck> checks = const [],
  bool checksOpen = false,
}) {
  var landings = sections.fold(0, (most, s) => math.max(most, s.landed ?? 0));
  return SearchResultsState(
    query: 'dune',
    scope: only == null ? const SearchScope.all() : onlyScopeOf(only),
    generation: 1,
    sections: [
      for (final section in sections)
        section.hits.isEmpty || section.landed != null
            ? section
            : SearchSection(
                provider: section.provider,
                status: section.status,
                landed: ++landings,
                failure: section.failure,
                hits: section.hits,
              ),
    ],
    checks: checks,
    checksOpen: checksOpen,
  );
}

/// Gives the holder of the screen shown [state] and draws it.
Future<void> holdSearch(WidgetTester tester, SearchResultsState state) async {
  ProviderScope.containerOf(
    tester.element(find.byType(SearchScreen)),
    listen: false,
  ).read(heldSearchState.notifier).give(state);
  await tester.pump();
  await tester.pump();
}
