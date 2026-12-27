// Plan 3S (Task 3S-9, decision 25): what a grid's page carries for a source
// whose service counts for itself, as a Stremio add-on does.
//
// - How many entries the service has sent travels in the page (GridBatch), the
//   request (GridRequest) and the kept list (KeptList), those the source left
//   out too. A source that says nothing is counted by its items.
// - A request says whether the list being built has a title already (holds).
// - A title's id (titleIdOf) is the same for two targets just when they name
//   one title (sameTitleOf).
//
// Every address is synthetic.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/browse/grid_source.dart';
import 'package:skystream/common/browse/kept_lists.dart';
import 'package:skystream/common/browse/kept_place.dart';

import '../../support/grid_fakes.dart';

/// A list of ten items kept after its first page, whose service sent [sent].
KeptList _kept({int? sent}) => KeptList(
  target: const ProviderSectionGrid('home-providers', 'trending'),
  items: gridItems(10),
  pages: 1,
  more: true,
  fetchedAt: DateTime(2026, 12, 22, 10),
  sent: sent,
);

void main() {
  test('a page counts the entries it was sent, or else its items', () {
    expect(GridBatch(items: gridItems(97), more: true, sent: 100).sent, 100);
    expect(GridBatch(items: gridItems(97), more: true).sent, 97);
    expect(const GridBatch(items: [], more: false).sent, 0);
    // Every entry left out, which is no empty answer.
    expect(const GridBatch(items: [], more: false, sent: 20).sent, 20);
  });

  test('a request counts the entries the pages before it were sent, or else '
      'the items they gave', () {
    final scope = CallScope();
    GridRequest request({int? sent}) => GridRequest(
      page: 1,
      loaded: 97,
      filter: null,
      scope: scope,
      sent: sent,
    );
    expect(request(sent: 100).sent, 100);
    expect(request().sent, 97);
  });

  test('a request holds what its pager says it does, and nothing when it '
      'says nothing', () {
    final asked = <TitleTarget>[];
    GridRequest request({bool Function(TitleTarget)? holds}) => GridRequest(
      page: 1,
      loaded: 1,
      filter: null,
      scope: CallScope(),
      holds: holds,
    );
    final telling = request(
      holds: (target) {
        asked.add(target);
        return target == gridItem(0).target;
      },
    );
    expect(telling.holds(gridItem(0).target), isTrue);
    expect(telling.holds(gridItem(1).target), isFalse);
    expect(asked, [gridItem(0).target, gridItem(1).target]);
    expect(request().holds(gridItem(0).target), isFalse);
  });

  test('a kept list keeps the count, or else counts its items, and is equal by '
      'it', () {
    expect(_kept(sent: 13).sent, 13);
    expect(_kept().sent, 10);
    expect(_kept(sent: 13), _kept(sent: 13));
    expect(_kept(sent: 13).hashCode, _kept(sent: 13).hashCode);
    expect(_kept(sent: 13), isNot(_kept(sent: 14)));
    expect(_kept(sent: 10), _kept(), reason: 'said, or counted');
  });

  test("a title's id is the same just when two targets name one title", () {
    const plugin = ExtensionId(ExtensionSystem.skystream, 'com.example.place');
    const targets = <TitleTarget>[
      StremioTitle('movie', 'tt1', addonRef: '0123456789abcdef', name: 'One'),
      StremioTitle('movie', 'tt1', addonRef: '0123456789abcdef', name: 'Un'),
      StremioTitle('movie', 'tt1', addonRef: '0123456789abcdef'),
      StremioTitle('movie', 'tt1', addonRef: 'fedcba9876543210', name: 'One'),
      StremioTitle('movie', 'tt1', name: 'One'),
      StremioTitle('series', 'tt1', name: 'One'),
      StremioTitle('movie', 'tt2', name: 'One'),
      // Words that read the same joined, but for where each one ends.
      StremioTitle('movie id tt1', 'x'),
      StremioTitle('movie', 'tt1 id x'),
      TmdbTitle(TmdbKind.movie, 1, name: 'One'),
      TmdbTitle(TmdbKind.tv, 1, name: 'One'),
      AniListTitle(1, name: 'One'),
      ProviderTitle(plugin, 'https://site.test/title/a', name: 'One'),
      ProviderTitle(plugin, 'https://site.test/title/a'),
      ProviderTitle(plugin, 'https://site.test/title/a', provider: 'mirror'),
      ProviderTitle(plugin, 'https://site.test/title/b', name: 'One'),
    ];
    for (final a in targets) {
      for (final b in targets) {
        expect(
          titleIdOf(a) == titleIdOf(b),
          sameTitleOf(a, b),
          reason: '$a and $b',
        );
      }
    }
  });
}
