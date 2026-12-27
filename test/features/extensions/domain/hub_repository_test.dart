// What the page of one repository shows of the shelf (plan 6C-8): which rows
// stand where, what "Install all" takes, and what never moves while the page is
// open. Everything is made up.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart' show ExtensionFailureKinds;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/features/extensions/domain/hub_facts.dart';
import 'package:skystream/features/extensions/domain/hub_filter.dart';
import 'package:skystream/features/extensions/domain/hub_rows.dart';
import 'package:skystream/features/extensions/domain/hub_system.dart';
import 'package:skystream/features/extensions/domain/hub_visit.dart'
    show HubDone;

import 'support/hub_shelf.dart';

/// The page of the repository `one`, step by step.
final class _Steps {
  HubRepositoryPage? page;

  HubRepositoryPage step(
    ShelfView? shelf, {
    HubFacts facts = const HubFacts(),
    ({String query, Set<String> ids})? found,
    HubFilter filter = HubFilter.none,
  }) => page = hubRepositoryOf(
    tokenOf('one'),
    system: HubSystem.skystream,
    shelf: shelf,
    facts: facts,
    last: page,
    found: found == null
        ? null
        : (query: found.query, ids: {for (final id in found.ids) idOf(id)}),
    filter: filter,
  );
}

HubRepositoryPage _pageOf(
  ShelfView? shelf, {
  HubFacts facts = const HubFacts(),
}) => _Steps().step(shelf, facts: facts);

List<String> _names(HubRepositoryPage page) =>
    page.rows.names(HubSectionKind.listed);

HubExtensionRow _row(HubRepositoryPage page, String id) => [
  for (final section in page.rows.sections)
    for (final row in section.rows)
      if (row case final HubExtensionRow row when row.item.id == idOf(id)) row,
].single;

HubFacts _failed(String id) => HubFacts(
  work: {
    idOf(id): HubWorkFailed(
      action: HubAction.install,
      from: tokenOf('one'),
      fault: faultOf(CatalogFaultCode.timeout),
    ),
  },
);

void main() {
  group('its rows', () {
    test('are all that it lists, in one list by name, whatever is installed, '
        'new or has failed', () {
      final page = _pageOf(
        shelfOf(
          installed: [
            installedOf('bay', from: 'one'),
            installedOf('ash', from: 'one', offered: '2'),
            installedOf('other', from: 'two'),
          ],
          repositories: [
            repositoryOf(
              'one',
              items: [
                itemOf('ash', version: '2'),
                itemOf('bay'),
                itemOf('cove'),
                itemOf('dune', isNew: true),
                itemOf('east'),
              ],
            ),
            repositoryOf('two', items: [itemOf('other')]),
          ],
        ),
        facts: _failed('east'),
      );
      expect(page.rows.sections.single.kind, HubSectionKind.listed);
      expect(_names(page), ['ash', 'bay', 'cove', 'dune', 'east']);
      expect((page.listed, page.there), (5, 2));
      expect(_row(page, 'bay').isThere, isTrue);
      expect(_row(page, 'cove').isThere, isFalse);
      expect(_row(page, 'east').note, isA<HubFailed>());
      expect(page.toInstall, [idOf('cove'), idOf('dune'), idOf('east')]);
      expect((page.isKnown, page.isGone), (true, false));
      expect(page.row?.lists, 5);
      expect(page.row?.installed, 2);
    });

    test(
      'name the repository an installed copy is from when it is another, and '
      '"Install all" leaves it out',
      () {
        final page = _pageOf(
          shelfOf(
            installed: [installedOf('ash', from: 'two')],
            repositories: [
              repositoryOf('one', items: [itemOf('ash'), itemOf('bay')]),
              repositoryOf('two', title: 'Harbour', items: [itemOf('ash')]),
            ],
          ),
        );
        final ash = _row(page, 'ash');
        expect(ash.elsewhere?.name.shown, 'Harbour');
        expect(
          ash.control,
          isA<HubInstall>().having((it) => it.copy, 'copy', isTrue),
        );
        expect(page.toInstall, [idOf('bay')]);
        expect((page.elsewhere, page.there), (1, 1));
      },
    );

    test('are found by a search, which changes nothing of what "Install all" '
        'takes', () {
      final steps = _Steps();
      final shelf = shelfOf(
        repositories: [
          repositoryOf('one', items: [itemOf('ash'), itemOf('bay')]),
        ],
      );
      steps.step(shelf);
      final found = steps.step(shelf, found: (query: 'ba', ids: {'bay'}));
      expect(_names(found), ['bay']);
      expect(found.query, 'ba');
      expect(found.toInstall, [idOf('ash'), idOf('bay')]);
      expect(found.listed, 2);

      final none = steps.step(shelf, found: (query: 'zz', ids: {}));
      expect(none.rows.foundNothing, isTrue);
      expect(none.rows.sections, isEmpty);

      final all = steps.step(shelf);
      expect(_names(all), ['ash', 'bay']);
      expect(all.query, isEmpty);
    });
  });

  group('while the page is open', () {
    ShelfView shelf(
      List<ShelfItem> items, {
      List<ShelfInstalled> installed = const [],
      CatalogFault? fault,
    }) => shelfOf(
      installed: installed,
      repositories: [repositoryOf('one', items: items, fault: fault)],
    );

    test('what is installed says so where it stands, and what is removed too', () {
      final steps = _Steps();
      final items = [itemOf('ash'), itemOf('bay'), itemOf('cove')];
      steps.step(shelf(items, installed: [installedOf('cove', from: 'one')]));
      final page = steps.step(
        shelf(items, installed: [installedOf('ash', from: 'one')]),
      );
      expect(_names(page), ['ash', 'bay', 'cove']);
      expect(_row(page, 'ash').note, const HubSaid(HubDone.installed));
      expect(_row(page, 'cove').note, const HubSaid(HubDone.removed));
      expect(page.there, 1);
      expect(page.toInstall, [idOf('bay'), idOf('cove')]);
      // The next visit has them where they were, and says nothing of the last.
      final next = _pageOf(
        shelf(items, installed: [installedOf('ash', from: 'one')]),
      );
      expect(_names(next), ['ash', 'bay', 'cove']);
      expect(_row(next, 'ash').note, isNull);
    });

    test('what the list has anew goes to the end, and what it no longer has '
        'stays', () {
      final steps = _Steps();
      steps.step(shelf([itemOf('bay'), itemOf('cove')]));
      final page = steps.step(
        shelf([itemOf('ash', isNew: true), itemOf('cove')]),
      );
      expect(_names(page), ['bay', 'cove', 'ash']);
      expect(page.toInstall, [idOf('cove'), idOf('ash')]);
      expect(_row(page, 'bay').note, isA<HubNoLongerListed>());
    });

    test('the marks of the new ones stay, though they count as seen', () {
      final steps = _Steps();
      steps.step(shelf([itemOf('ash', isNew: true), itemOf('bay')]));
      final page = steps.step(shelf([itemOf('ash'), itemOf('bay')]));
      expect(_row(page, 'ash').item.isNew, isTrue);
      expect(_row(page, 'bay').item.isNew, isFalse);
      // The next visit has none.
      expect(
        _row(_pageOf(shelf([itemOf('ash'), itemOf('bay')])), 'ash').item.isNew,
        isFalse,
      );
    });

    test('a check that fails keeps the rows, and says why', () {
      final steps = _Steps();
      final items = [itemOf('ash'), itemOf('bay')];
      final before = steps.step(shelf(items));
      final page = steps.step(
        shelf(items, fault: faultOf(CatalogFaultCode.timeout)),
      );
      expect(page.rows.sections, same(before.rows.sections));
      expect(page.row?.state, HubListState.failed);
      expect(page.row?.fault?.code, CatalogFaultCode.timeout);
    });

    test('a step that changes nothing gives the same rows', () {
      final steps = _Steps();
      final view = shelf([itemOf('ash'), itemOf('bay')]);
      final first = steps.step(view);
      final second = steps.step(view);
      expect(second, first);
      expect(second.rows.sections, same(first.rows.sections));
      expect(second.toInstall, same(first.toInstall));
      expect(second.row, same(first.row));
    });
  });

  group('a token', () {
    test(
      'that no repository has is only gone once the shelf knows them all',
      () {
        expect(_pageOf(null).rows.isReading, isTrue);
        for (final shelf in [null, shelfOf(repositories: null)]) {
          final page = _pageOf(shelf);
          expect((page.isKnown, page.isGone), (false, false));
        }
        final gone = _pageOf(shelfOf());
        expect((gone.isKnown, gone.isGone), (true, true));
      },
    );

    test('of a repository that went keeps its last words', () {
      final steps = _Steps();
      steps.step(
        shelfOf(
          repositories: [
            repositoryOf('one', title: 'Nimbus', items: [itemOf('ash')]),
          ],
        ),
      );
      final page = steps.step(shelfOf());
      expect(page.isGone, isTrue);
      expect(page.row?.name.shown, 'Nimbus');
      expect(page.toInstall, isEmpty);
    });
  });

  test('a list that nobody has read is empty and says which it is', () {
    final shelf = shelfOf(repositories: [repositoryOf('one', items: null)]);
    final page = _pageOf(shelf);
    expect(page.row?.state, HubListState.unread);
    expect(page.rows.isReading, isFalse);
    expect(page.toInstall, isEmpty);
    expect(page.listed, 0);
  });

  test('one that failed to install, from here, is taken again', () {
    final page = _pageOf(
      shelfOf(
        repositories: [
          repositoryOf('one', items: [itemOf('ash'), itemOf('bay')]),
        ],
      ),
      facts: _failed('bay'),
    );
    expect(_names(page), ['ash', 'bay']);
    expect(page.toInstall, [idOf('ash'), idOf('bay')]);
  });

  test('an installed copy that does not load says so in its place', () {
    final page = _pageOf(
      shelfOf(
        installed: [
          installedOf('ash', from: 'one'),
          installedOf(
            'bay',
            from: 'one',
            failure: failureOf(
              ExtensionFailureKinds.load,
              CatalogFaultCode.timeout,
              attempts: 2,
            ),
          ),
        ],
        repositories: [
          repositoryOf('one', items: [itemOf('ash'), itemOf('bay')]),
        ],
      ),
    );
    expect(_names(page), ['ash', 'bay']);
    expect(_row(page, 'bay').note, isA<HubNotLoading>());
    expect(page.toInstall, isEmpty);
  });

  // Between the end of an install and the shelf's next reading.
  test('what was installed a moment ago is not counted by "Install all"', () {
    final shelf = shelfOf(
      repositories: [
        repositoryOf('one', items: [itemOf('ash'), itemOf('bay')]),
      ],
    );
    final from = tokenOf('one');
    final steps = _Steps();
    var page = steps.step(shelf);
    expect(page.toInstall, hasLength(2));
    page = steps.step(
      shelf,
      facts: HubFacts(
        work: {
          idOf('ash'): HubWorkRuns(
            action: HubAction.install,
            version: '1',
            from: from,
          ),
        },
      ),
    );
    expect(page.toInstall, [idOf('bay')]);
    page = steps.step(
      shelf,
      facts: HubFacts(
        work: {
          idOf('ash'): HubWorkDone(
            action: HubAction.install,
            version: '1',
            from: from,
          ),
        },
      ),
    );
    expect(page.toInstall, [idOf('bay')], reason: 'its row says "Installed"');
  });

  // v2 recorded no address for some copies, and the shelf names a repository that
  // lists such a one, with `fromOwn` false.
  test('a copy whose source nobody knows is not "from another repository", '
      'nor from the one whose page this is', () {
    final page = _pageOf(
      shelfOf(
        installed: [installedOf('ash', from: 'one', own: false)],
        repositories: [
          repositoryOf('one', items: [itemOf('ash')]),
        ],
      ),
    );
    expect(
      _row(page, 'ash').elsewhere,
      isNull,
      reason: '"Installed from" itself',
    );
    expect(page.elsewhere, 0, reason: '"1 comes from another repository"');
  });
}
