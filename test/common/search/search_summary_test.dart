// Search's status line counts (plan 3G, Ruling 3G-9; SRCH-11; plan 3I, decision
// 8), from a query's sections in scope: each section is a provider. What ended
// with an answer has answered, results, none, or cut short with titles; what
// ended with nothing to go by has failed; what waits at its site's check has
// done neither; the rest still search.
//
// Every provider and title is made up.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show ProviderTitle;
import 'package:skystream/common/extensions/failure_reason.dart';
import 'package:skystream/common/extensions/search_fan_out.dart';
import 'package:skystream/common/extensions/search_sources.dart' show SearchHit;
import 'package:skystream/common/search/search_summary.dart';

import '../../support/search_fakes.dart';

/// [packageName]'s section, standing at [status], with [hits] titles.
SearchSection _section(
  String packageName,
  SearchSectionStatus status, {
  int hits = 0,
  FailureReason? failure,
}) {
  final provider = skyEntry(packageName);
  return SearchSection(
    provider: provider,
    status: status,
    failure: failure,
    hits: [
      for (var index = 0; index < hits; index++)
        SearchHit(
          title: 'Title $index',
          target: ProviderTitle(
            provider.plugin,
            'https://site.test/$packageName/$index',
            name: 'Title $index',
          ),
        ),
    ],
  );
}

void main() {
  final results = _section('com.results', SearchSectionStatus.results, hits: 3);
  final none = _section('com.none', SearchSectionStatus.none);
  final searching = _section('com.searching', SearchSectionStatus.searching);
  final failed = _section(
    'com.failed',
    SearchSectionStatus.failed,
    failure: FailureReason.offline,
  );
  final cutEmpty = _section('com.cut', SearchSectionStatus.cutShort);
  final cutHits = _section(
    'com.cut.hits',
    SearchSectionStatus.cutShort,
    hits: 2,
  );

  test('each provider counts once: with titles, whole or cut short, or none it '
      'answered; failed, or cut short with none, it failed', () {
    expect(
      searchSummaryOf(const []),
      const SearchSummary(providers: 0, answered: 0),
      reason: 'before a query, nothing in scope',
    );
    expect(
      searchSummaryOf([results, none, searching, failed, cutEmpty, cutHits]),
      const SearchSummary(providers: 6, answered: 3, failed: 2),
    );
    // The caller hands the sections in scope: one scoped to a single
    // section counts that one.
    expect(
      searchSummaryOf([none]),
      const SearchSummary(providers: 1, answered: 1),
    );
    expect(
      searchSummaryOf([searching]),
      const SearchSummary(providers: 1, answered: 0),
    );
  });

  test("one at its site's check has neither answered nor failed, however it "
      'ended', () {
    final sections = [results, none, searching, failed];
    expect(
      searchSummaryOf(
        sections,
        atCheck: {none.provider.id, searching.provider.id, failed.provider.id},
      ),
      const SearchSummary(providers: 4, answered: 1, atCheck: 3),
    );
    expect(
      searchSummaryOf(sections, atCheck: {failed.provider.id, 'another'}),
      const SearchSummary(providers: 4, answered: 2, atCheck: 1),
    );
  });

  test('it has ended once none searches and none waits at a check, and all '
      'answered when none failed', () {
    for (final (sections, atCheck, ended, all) in [
      ([results, searching], const <String>{}, false, false),
      ([results, failed], const <String>{}, true, false),
      ([results, failed], {failed.provider.id}, false, false),
      ([results, none, cutHits], const <String>{}, true, true),
      ([failed, cutEmpty], const <String>{}, true, false),
      ([none], {none.provider.id}, false, false),
    ]) {
      final summary = searchSummaryOf(sections, atCheck: atCheck);
      expect(
        (summary.ended, summary.allAnswered),
        (ended, all),
        reason: '$summary',
      );
    }
    // A plugin still loads that may bring another.
    for (final sections in [
      [none],
      [results, failed],
    ]) {
      final summary = searchSummaryOf(sections, more: true);
      expect(
        (summary.ended, summary.allAnswered),
        (false, false),
        reason: '$summary',
      );
    }
  });

  test('a value: equal by its counts, and its text holds them alone', () {
    const summary = SearchSummary(
      providers: 9,
      answered: 2,
      failed: 3,
      atCheck: 4,
    );
    expect(
      summary,
      searchSummaryOf(
        [
          results,
          none,
          for (var at = 0; at < 3; at++)
            _section('com.f$at', SearchSectionStatus.failed),
          for (var at = 0; at < 4; at++)
            _section('com.c$at', SearchSectionStatus.none),
        ],
        atCheck: {for (var at = 0; at < 4; at++) skyEntry('com.c$at').id},
      ),
    );
    for (final other in const [
      SearchSummary(providers: 8, answered: 2, failed: 3, atCheck: 4),
      SearchSummary(providers: 9, answered: 1, failed: 3, atCheck: 4),
      SearchSummary(providers: 9, answered: 2, failed: 2, atCheck: 4),
      SearchSummary(providers: 9, answered: 2, failed: 3, atCheck: 3),
    ]) {
      expect(other, isNot(summary));
    }
    expect(
      '$summary',
      'SearchSummary(providers: 9, answered: 2, failed: 3, atCheck: 4)',
    );
  });
}
