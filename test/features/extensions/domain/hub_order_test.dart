// How the repositories stand on a hub (owner, 26 December 2026): those that
// something is installed from first, each group A to Z, and nothing that stands
// moves while the hub is open. Everything is made up.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/features/extensions/domain/hub_facts.dart';
import 'package:skystream/features/extensions/domain/hub_order.dart';
import 'package:skystream/features/extensions/domain/hub_search.dart'
    show HubFound;
import 'package:skystream/features/extensions/domain/hub_system.dart';

import 'support/hub_shelf.dart';

const _inUse = HubSectionKind.inUse;
const _more = HubSectionKind.repositories;
const _collections = HubSectionKind.collections;

List<String> _tokens(List<String> names) => [
  for (final name in names) tokenOf(name),
];

ShelfView _shelf(List<String> names, {Map<String, String> from = const {}}) =>
    shelfOf(
      installed: [
        for (final MapEntry(key: id, value: name) in from.entries)
          installedOf(id, from: name),
      ],
      repositories: [for (final name in names) repositoryOf(name)],
    );

void main() {
  test('what something is installed from stands first, each group by name, '
      'however it is written', () {
    final rows = rowsOf(
      shelfOf(
        installed: [
          installedOf('x', from: 'four'),
          installedOf('y', from: 'one'),
          // Nobody knows where this copy is from: it uses none.
          installedOf('z', from: 'two', own: false),
        ],
        repositories: [
          repositoryOf('one', title: 'Zephyr'),
          repositoryOf('two', title: 'orbit'),
          repositoryOf('three', title: 'Nimbus'),
          repositoryOf('four', title: 'ember'),
          repositoryOf('five', title: 'Orbit'),
          collectionOf('b'),
          collectionOf('a'),
        ],
      ),
    );
    expect(rows.keys(_inUse), _tokens(['four', 'one']));
    expect(rows.keys(_more), [
      tokenOf('three'),
      ..._tokens(['two', 'five'])..sort(),
    ]);
    expect(rows.keys(_collections), _tokens(['a', 'b']));
  });

  test('one without a name stands by where it is', () {
    final rows = rowsOf(
      shelfOf(
        repositories: [
          repositoryOf('m'),
          repositoryOf('x', named: false, host: 'lists.test'),
          repositoryOf('a'),
        ],
      ),
    );
    expect(rows.keys(_more), _tokens(['a', 'x', 'm']));
  });

  test(
    'installing from one, and removing the last one, moves no row before the '
    'hub is opened again',
    () {
      final steps = HubSteps()..step(_shelf(['a', 'b', 'c'], from: {'x': 'b'}));
      final now = _shelf(['a', 'b', 'c'], from: {'y': 'c'});
      var rows = steps.step(now);
      expect(rows.keys(_inUse), _tokens(['b']));
      expect(rows.keys(_more), _tokens(['a', 'c']));
      expect(rows.repository('c').installed, 1, reason: 'its row says it');

      // A check that the person started is over: that is no reason either.
      rows = steps.step(now, visitEnds: true);
      expect(rows.keys(_inUse), _tokens(['b']));

      // Nor is a search in between.
      steps.step(
        now,
        found: const HubFound(
          query: 'q',
          installed: [],
          listed: [],
          repositories: [],
        ),
      );
      expect(steps.step(now).keys(_inUse), _tokens(['b']));

      rows = steps.step(now, isOpened: true);
      expect(rows.keys(_inUse), _tokens(['c']));
      expect(rows.keys(_more), _tokens(['a', 'b']));
    },
  );

  test('one that is added comes in at its place, and one that something is '
      'installed from by then in the first group', () {
    final steps = HubSteps()..step(_shelf(['b', 'd'], from: {'x': 'd'}));
    final rows = steps.step(
      _shelf(['b', 'd', 'c', 'a', 'e'], from: {'x': 'd', 'y': 'a'}),
    );
    expect(rows.keys(_inUse), _tokens(['a', 'd']));
    expect(rows.keys(_more), _tokens(['b', 'c', 'e']));
  });

  test('a list that is read later and names its repository in another way '
      'moves no row', () {
    ShelfView at(String? title) => shelfOf(
      repositories: [
        repositoryOf('m'),
        repositoryOf('x', named: title != null, title: title, host: 'z.test'),
      ],
    );
    final steps = HubSteps()..step(at(null));
    final rows = steps.step(at('Ash'));
    expect(rows.repository('x').name.shown, 'Ash');
    expect(rows.keys(_more), _tokens(['m', 'x']));
    expect(
      steps.step(at('Ash'), isOpened: true).keys(_more),
      _tokens(['x', 'm']),
    );
  });

  test('one that goes keeps its place until the visit ends', () {
    final steps = HubSteps()..step(_shelf(['a', 'b', 'c']));
    final left = _shelf(['a', 'c']);
    final rows = steps.step(left);
    expect(rows.keys(_more), _tokens(['a', 'b', 'c']));
    expect(rows.section(_more)!.count, 2);
    expect(steps.step(left, visitEnds: true).keys(_more), _tokens(['a', 'c']));
  });

  test('the last one of a group, gone, takes the group with it', () {
    final steps = HubSteps()..step(_shelf(['a', 'b'], from: {'x': 'a'}));
    final rows = steps.step(_shelf(['b']), visitEnds: true);
    expect(rows.section(_inUse), isNull);
    expect(rows.keys(_more), _tokens(['b']));
  });

  test('before the first list is read there is none', () {
    final steps = HubSteps()..step(shelfOf(repositories: null));
    expect(steps.rows!.sections, isEmpty);
    final rows = steps.step(_shelf(['b', 'a'], from: {'x': 'b'}));
    expect(rows.keys(_inUse), _tokens(['b']));
    expect(rows.keys(_more), _tokens(['a']));
  });

  test('a step without news gives the order itself', () {
    final shelf = _shelf(['a', 'b'], from: {'x': 'a'});
    final order = HubOrder.none.step(shelf);
    expect(order.step(shelf), same(order));
    expect(order.step(shelf, dropsGone: true), same(order));
    final again = order.step(_shelf(['a', 'b'], from: {'x': 'b'}));
    expect(again.inUse, same(order.inUse));
    expect(again.more, same(order.more));
    final left = HubLeft(name: HubName.of(repositoryOf('b')), of: {idOf('y')});
    final gone = order.step(
      _shelf(['a']),
      dropsGone: true,
      left: {tokenOf('b'): left},
    );
    expect(gone.more, _tokens(['b']), reason: 'its row offers to delete it');
  });
}
