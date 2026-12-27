// What narrows the extensions of a page (owner, 26 December 2026): what is
// installed, a kind of titles and a language, which chips there are, and what a
// filter leaves of a page. Everything is made up.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/features/extensions/domain/hub_facts.dart';
import 'package:skystream/features/extensions/domain/hub_filter.dart';
import 'package:skystream/features/extensions/domain/hub_rows.dart';
import 'package:skystream/features/extensions/domain/hub_system.dart';
import 'package:skystream/features/extensions/domain/hub_visit.dart'
    show HubDone;

import 'support/hub_shelf.dart';

HubFacets _facets(List<(List<String> types, List<String> languages)> items) =>
    HubFacets.of([
      for (final (index, (types, languages)) in items.indexed)
        itemOf('x$index', types: types, languages: languages),
    ]);

const _there = HubFilter(isThere: true);

void main() {
  group('the chips', () {
    test('are the kinds that some bring, the most frequent first', () {
      final facets = _facets([
        (['movie', 'Live'], []),
        (['TvSeries', 'Movies'], []),
        (['series', 'movie'], []),
        (['Anime', 'series'], []),
        ([], []),
      ]);
      expect(
        [for (final type in facets.kinds) hubKindOf(type)],
        // Three each, then by name.
        ['movie', 'series', 'anime', 'live'],
      );
    });

    test('are none for a kind that all bring, and none for adults', () {
      final facets = _facets([
        (['movie', 'NSFW'], []),
        (['Movie', 'live'], []),
      ]);
      expect(facets.kinds, ['live']);
      expect(_facets([]), const HubFacets());
    });

    test('are eight kinds at the most', () {
      final facets = _facets([
        for (var i = 0; i < 12; i++) (['kind$i'], []),
      ]);
      expect(facets.kinds, hasLength(8));
    });

    test('have the languages where there are two, each once however it is '
        'written', () {
      expect(
        _facets([
          ([], ['EN', 'pt_BR']),
          ([], ['en', 'pt-br', ' ']),
        ]).languages,
        ['en', 'pt-br'],
      );
      expect(
        _facets([
          ([], ['EN']),
          ([], ['en']),
        ]).languages,
        isEmpty,
      );
    });
  });

  group('a kind and a language', () {
    test('are one, however an extension writes them', () {
      expect(
        [
          for (final type in ['Movies', 'movie']) hubKindOf(type),
        ],
        ['movie', 'movie'],
      );
      expect(
        [
          for (final type in ['tv', 'TvSeries', 'tv-series']) hubKindOf(type),
        ],
        ['series', 'series', 'series'],
      );
      expect(hubKindOf('tv', tvIsLive: true), 'live');
      expect(hubKindOf('Asian Drama'), hubKindOf('AsianDrama'));
      expect(hubKindOf(' '), isNull);
      expect(hubLanguageOf(' '), isNull);
    });

    test('both have to match', () {
      final item = itemOf('x', types: ['Movies'], languages: ['pt_BR']);
      bool takes(HubFilter filter, {bool isIn = false}) =>
          filter.takes(item, isIn: isIn);
      expect(takes(HubFilter.none), isTrue);
      expect(takes(const HubFilter(kind: 'movie')), isTrue);
      expect(takes(const HubFilter(kind: 'series')), isFalse);
      expect(takes(const HubFilter(kind: 'movie', language: 'pt-br')), isTrue);
      expect(takes(const HubFilter(kind: 'movie', language: 'en')), isFalse);
      expect((takes(_there), takes(_there, isIn: true)), (false, true));
      expect(_there.withLanguage('en').withLanguage(null), _there);
    });
  });

  group('a page', () {
    final items = [
      itemOf('ash', types: ['movie'], languages: ['en']),
      itemOf('bay', types: ['series'], languages: ['hi']),
      itemOf('cove', types: ['movie', 'series'], languages: ['en']),
    ];
    ShelfView shelf(Set<String> installed) => shelfOf(
      installed: [for (final id in installed) installedOf(id, from: 'one')],
      repositories: [repositoryOf('one', items: items)],
    );
    HubRepositoryPage step(
      ShelfView shelf, {
      HubRepositoryPage? last,
      HubFilter filter = HubFilter.none,
      ({String query, Set<ExtensionId> ids})? found,
    }) => hubRepositoryOf(
      tokenOf('one'),
      system: HubSystem.skystream,
      shelf: shelf,
      facts: const HubFacts(),
      last: last,
      filter: filter,
      found: found,
    );
    List<String> names(HubRepositoryPage page) =>
        page.rows.names(HubSectionKind.listed);

    test('shows what the filter takes, and counts everything', () {
      final page = step(shelf({'ash'}), filter: const HubFilter(kind: 'movie'));
      expect(names(page), ['ash', 'cove']);
      expect((page.listed, page.there), (3, 1));
      expect(page.toInstall, [idOf('bay'), idOf('cove')], reason: 'of all');
      expect(page.facets.languages, ['en', 'hi']);
      expect(page.rows.foundNothing, isFalse);
    });

    test('takes a search and a filter together', () {
      final page = step(
        shelf({}),
        filter: const HubFilter(kind: 'movie'),
        found: (query: 'a', ids: {idOf('ash'), idOf('bay')}),
      );
      expect(names(page), ['ash']);
      final none = step(
        shelf({}),
        filter: const HubFilter(kind: 'movie'),
        found: (query: 'bay', ids: {idOf('bay')}),
      );
      expect(names(none), isEmpty);
      expect((none.rows.foundNothing, none.listed), (true, 3));
    });

    test('keeps the row of one that is removed under "Installed" until the '
        'filter is chosen again', () {
      final before = step(shelf({'ash', 'bay'}), filter: _there);
      expect(names(before), ['ash', 'bay']);
      final after = step(shelf({'bay'}), last: before, filter: _there);
      expect(names(after), ['ash', 'bay']);
      expect(after.there, 1);
      expect(
        (after.rows.section(HubSectionKind.listed)!.rows.first
                as HubExtensionRow)
            .note,
        const HubSaid(HubDone.removed),
      );
      final all = step(shelf({'bay'}), last: after);
      expect(names(all), ['ash', 'bay', 'cove']);
      expect(names(step(shelf({'bay'}), last: all, filter: _there)), ['bay']);
    });

    test('shows one that is installed meanwhile under "Installed"', () {
      final before = step(shelf({'bay'}), filter: _there);
      final after = step(shelf({'ash', 'bay'}), last: before, filter: _there);
      expect(names(after), ['ash', 'bay']);
    });

    test('keeps its chips as they were while one is chosen', () {
      const hindi = HubFilter(language: 'hi');
      final before = step(shelf({}));
      final chosen = step(shelf({}), last: before, filter: hindi);
      expect(names(chosen), ['bay']);
      // The only one in that language isn't listed any more, and its row stands.
      final less = shelfOf(
        repositories: [
          repositoryOf('one', items: [items.first, items.last]),
        ],
      );
      final after = step(less, last: chosen, filter: hindi);
      expect(names(after), ['bay']);
      expect(after.facets, before.facets);
      final all = step(less, last: after);
      expect(all.facets.languages, isEmpty);
    });

    test('knows whether a filter leaves anything', () {
      final page = step(shelf({'ash'}));
      expect(page.leavesAny(HubFilter.none), isTrue);
      expect(page.leavesAny(_there), isTrue);
      expect(page.leavesAny(_there.withLanguage('hi')), isFalse);
      expect(
        page.leavesAny(const HubFilter(kind: 'series', language: 'hi')),
        isTrue,
      );
      expect(step(shelf({})).leavesAny(_there), isFalse);
    });
  });

  group('all that is installed', () {
    ShelfView shelf(Set<String> ids) => shelfOf(
      installed: [
        for (final id in ids)
          installedOf(
            id,
            from: id == 'cove' ? 'two' : 'one',
            failure: id == 'cove'
                ? failureOf('update', CatalogFaultCode.serverError, attempts: 2)
                : null,
          ),
      ],
      repositories: [repositoryOf('one'), repositoryOf('two')],
    );

    test('is one list from everywhere, what waits for the person first, and '
        'closes when nothing is left', () {
      final steps = InstalledSteps();
      final rows = steps.step(shelf({'ash', 'bay', 'cove'}));
      expect(rows.names(HubSectionKind.installed), ['cove', 'ash', 'bay']);
      final page = steps.page!;
      expect(page.token, HubRepositoryPage.installed);
      expect((page.row, page.listed, page.there), (null, 3, 3));
      expect(page.toInstall, isEmpty);
      expect((page.isKnown, page.isGone), (true, false));

      steps.step(shelf({}));
      expect(steps.rows.names(HubSectionKind.installed), hasLength(3));
      expect(steps.page!.isGone, isFalse, reason: 'their rows say it');
      steps.step(shelf({}), visitEnds: true);
      expect(steps.page!.isGone, isTrue);
    });

    test('is narrowed no more once a new visit leaves nothing of what was '
        'chosen', () {
      const anime = HubFilter(kind: 'anime');
      ShelfView shelf(Set<String> ids) => shelfOf(
        installed: [
          for (final id in ids)
            ShelfInstalled(
              item: itemOf(id, types: [if (id == 'cove') 'Anime', 'Movie']),
              version: '1',
              enabled: true,
              fromOwn: true,
              repository: tokenOf('one'),
            ),
        ],
        repositories: [repositoryOf('one')],
      );
      HubRepositoryPage step(ShelfView shelf, {HubRepositoryPage? last}) =>
          hubInstalledOf(
            system: HubSystem.skystream,
            shelf: shelf,
            facts: const HubFacts(),
            last: last,
            filter: anime,
          );
      List<String> names(HubRepositoryPage page) =>
          page.rows.names(HubSectionKind.installed);

      final before = step(shelf({'ash', 'bay', 'cove'}));
      expect(names(before), ['cove']);
      expect(before.filter, anime);
      final after = step(shelf({'ash', 'bay'}), last: before);
      expect(names(after), ['cove']);
      expect(after.filter, anime);
      expect(after.facets, before.facets);

      final again = step(shelf({'ash', 'bay'}));
      expect(names(again), ['ash', 'bay']);
      expect(again.filter, HubFilter.none);
      expect(again.rows.foundNothing, isFalse);
    });

    test('is not known before the shelf is', () {
      final steps = InstalledSteps()..step(null);
      expect((steps.page!.isKnown, steps.page!.isGone), (false, false));
      expect(steps.rows.isReading, isTrue);
    });

    test('is found by a search', () {
      final steps = InstalledSteps()..step(shelf({'ash', 'bay'}));
      final found = steps.step(
        shelf({'ash', 'bay'}),
        found: (query: 'ba', ids: {'bay'}),
      );
      expect(found.names(HubSectionKind.installed), ['bay']);
      expect(steps.page!.listed, 2);
    });
  });
}
