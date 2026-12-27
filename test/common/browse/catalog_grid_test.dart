// Plan 3S (Task 3S-9; decision 25): an add-on's catalog from the add-on to the
// list its page shows, through the page's controller, the catalog's source and
// a real Stremio runtime.
//
// - Pages of any size, asked by how many entries came before; an empty page
//   and one with nothing new end the list; each title shows once.
// - A genre's list and All's.
// - What it keeps: over a page that fails, a tab switch, and a refresh of a
//   list 30 minutes old.
// - The add-on switched off, removed and put back while its grid shows.
//
// The add-ons, their addresses and the key in each are made up
// (stremio_catalog_fakes.dart). The clock stands at 10:00 until a case moves
// it.
import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart' show ValueKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/sky_extensions.dart' show StremioAddon;
import 'package:skystream/common/browse/grid_page_controller.dart';
import 'package:skystream/common/browse/grid_page_state.dart';
import 'package:skystream/common/browse/kept_lists.dart';
import 'package:skystream/common/extensions/failure_reason.dart';

import '../../support/stremio_catalog_fakes.dart';

const _page = ValueKey<String>('p1');

final _target = StremioCatalogGrid(addonRefAt('films.test'), 'movie', 'top');

/// The add-on: one catalog, which takes a genre and `skip`.
StremioAddon _films({bool enabled = true}) => addonAt(
  'films.test',
  enabled: enabled,
  catalogs: [
    catalogOf(
      'movie',
      'top',
      genres: ['Drama', 'Comedy'],
      extra: const [
        {'name': 'skip'},
      ],
    ),
  ],
);

final _other = addonAt('other.test', catalogs: [catalogOf('movie', 'top')]);

/// An entry the parser drops, as it has no id.
const _unreadable = {'type': 'movie', 'name': 'No id'};

/// The films of [ids], as an add-on sends them.
List<Map<String, Object?>> _entries(List<String> ids) => [
  for (final id in ids) entryOf(id),
];

/// 2026-12-22 10:00: when each case starts.
final _ten = DateTime(2026, 12, 22, 10);

/// The catalog's grid over its add-on, with its page listening as the app's
/// does.
final class _Grid {
  /// Shown once [answers] has said what the add-on sends: the grid asks its
  /// first page as it shows.
  _Grid(void Function(FakeCatalogHttp http) answers) {
    answers(rig.http);
    show();
  }

  final rig = CatalogRig(addons: [_films(), _other]);

  late ProviderSubscription<GridPageState> _shown;

  GridPageControllerProvider get _provider =>
      gridPageControllerProvider(_target, _page);

  FakeCatalogHttp get http => rig.http;

  GridPageState get state => rig.container.read(_provider);

  GridPageController get controller => rig.container.read(_provider.notifier);

  /// The list kept for the page.
  KeptList? get kept => rig.container.read(keptListsProvider).read(_page);

  /// The ids of the titles the grid shows.
  List<String> get ids => [
    for (final item in state.items) (item.target as StremioTitle).id,
  ];

  void show() => _shown = rig.container.listen(_provider, (_, _) {});

  /// A tab switch away: the controller goes.
  Future<void> leave() async {
    _shown.close();
    await pumpEventQueue();
    expect(rig.container.read(_provider.exists), isFalse);
  }

  /// Waits until the grid is as [done] says.
  Future<void> until(bool Function(GridPageState state) done) async {
    final reached = Completer<void>();
    final heard = rig.container.listen(_provider, (_, next) {
      if (!reached.isCompleted && done(next)) reached.complete();
    }, fireImmediately: true);
    await reached.future;
    heard.close();
  }

  /// Waits until no page loads.
  Future<void> settle() => until(
    (state) =>
        state.phase != GridPhase.loading && state.paging != GridPaging.loading,
  );

  /// Waits until another list has taken the place of the one of [generation].
  /// One with the same titles tells no listener, so the state is looked at.
  Future<void> replaced(int generation) async {
    while (state.generation == generation) {
      await pumpEventQueue(times: 1);
    }
  }

  /// Asks for the next page, as the page's pager does, and waits for it.
  Future<void> page() async {
    controller.loadMore();
    await settle();
  }
}

/// Runs [body] with the clock at 10:00, until it calls its `at` with how many
/// minutes past that it is.
Future<void> _atTen(Future<void> Function(void Function(int) at) body) {
  var now = _ten;
  return withClock(
    Clock(() => now),
    () => body((minutes) => now = _ten.add(Duration(minutes: minutes))),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('pages of 100, 20 and 97 land one after another, each asked by how many '
      'entries came before it, and an empty one ends the list', () async {
    final grid = _Grid((http) {
      http
        ..give('films.test movie/top', [_unreadable, ...entriesOf(99)])
        ..give('films.test movie/top skip=100', entriesOf(20, prefix: 'b'))
        ..give('films.test movie/top skip=120', entriesOf(97, prefix: 'c'))
        ..give('films.test movie/top skip=217', const []);
    });
    await grid.settle();
    expect(grid.ids, hasLength(99));
    await grid.page();
    expect(grid.ids, hasLength(119));
    await grid.page();
    expect(grid.ids, hasLength(216));
    expect(grid.state.paging, GridPaging.more);
    await grid.page();
    expect(grid.state.paging, GridPaging.done);
    await grid.page();
    expect(grid.ids, [
      for (var at = 1; at <= 99; at++) 'tt$at',
      for (var at = 1; at <= 20; at++) 'b$at',
      for (var at = 1; at <= 97; at++) 'c$at',
    ]);
    expect(grid.http.asked, [
      'films.test movie/top',
      'films.test movie/top skip=100',
      'films.test movie/top skip=120',
      'films.test movie/top skip=217',
    ]);
  });

  test('an add-on that takes no notice of the skip is asked once more, and the '
      'list ends with what it had', () async {
    final grid = _Grid((http) {
      http
        ..give('films.test movie/top', entriesOf(3))
        ..give('films.test movie/top skip=3', entriesOf(3));
    });
    await grid.settle();
    await grid.page();
    expect((grid.ids.length, grid.state.paging), (3, GridPaging.done));
    await grid.page();
    expect(grid.http.asked, hasLength(2));
  });

  test('a title sent twice shows once, in one page and across two', () async {
    final grid = _Grid((http) {
      http
        ..give('films.test movie/top', _entries(['tt1', 'tt2', 'tt1']))
        ..give(
          'films.test movie/top skip=3',
          _entries(['tt2', 'tt3', 'tt4', 'tt3']),
        )
        ..give('films.test movie/top skip=7', _entries(['tt5', 'tt1']));
    });
    await grid.settle();
    await grid.page();
    expect(grid.ids, ['tt1', 'tt2', 'tt3', 'tt4']);
    await grid.page();
    expect(grid.ids, ['tt1', 'tt2', 'tt3', 'tt4', 'tt5']);
  });

  test('a genre has a list of its own, counted from its start, and All the '
      'first again', () async {
    final grid = _Grid((http) {
      http
        ..give('films.test movie/top', entriesOf(3))
        ..give('films.test movie/top skip=3', entriesOf(2, prefix: 'b'))
        // Two of All's among them: another list, so they show.
        ..give('films.test movie/top genre=Drama', entriesOf(2))
        ..give(
          'films.test movie/top genre=Drama&skip=2',
          entriesOf(1, prefix: 'd'),
        );
    });
    await grid.settle();
    await grid.page();
    expect(grid.ids, hasLength(5));

    grid.controller.selectFilter('Drama');
    expect(grid.ids, isEmpty);
    await grid.settle();
    await grid.page();
    expect(grid.ids, ['tt1', 'tt2', 'd1']);

    grid.controller.selectFilter(null);
    await grid.settle();
    await grid.page();
    expect(grid.ids, ['tt1', 'tt2', 'tt3', 'b1', 'b2']);
  });

  test('a page that fails after the first keeps the first, and Retry asks for '
      'it again', () async {
    final grid = _Grid((http) {
      http
        ..give('films.test movie/top', entriesOf(3))
        ..fail('films.test movie/top skip=3');
    });
    await grid.settle();
    await grid.page();
    expect(grid.ids, hasLength(3));
    expect(
      (grid.state.phase, grid.state.paging, grid.state.reason),
      (GridPhase.loaded, GridPaging.failed, FailureReason.offline),
    );

    grid.http.give('films.test movie/top skip=3', entriesOf(2, prefix: 'b'));
    grid.controller.retry();
    await grid.settle();
    expect(grid.ids, ['tt1', 'tt2', 'tt3', 'b1', 'b2']);
    expect(grid.http.asked, [
      'films.test movie/top',
      'films.test movie/top skip=3',
      'films.test movie/top skip=3',
    ]);
  });

  test('a tab switch keeps the titles and the count, and asks nothing', () {
    return _atTen((at) async {
      final grid = _Grid((http) {
        http
          ..give('films.test movie/top', [_unreadable, ...entriesOf(2)])
          ..give('films.test movie/top skip=3', _entries(['tt2', 'b1']))
          ..give('films.test movie/top skip=5', _entries(['b1', 'c1']));
      });
      await grid.settle();
      await grid.page();
      await grid.leave();
      at(29);
      grid.show();
      expect(grid.state.phase, GridPhase.loaded);
      expect(grid.ids, ['tt1', 'tt2', 'b1']);
      await pumpEventQueue();
      expect(grid.http.asked, hasLength(2));
      await grid.page();
      expect(grid.ids, ['tt1', 'tt2', 'b1', 'c1']);
      expect(grid.http.asked.last, 'films.test movie/top skip=5');
    });
  });

  test('a list 30 minutes old shows at once, and is replaced whole by the same '
      'titles, its pages asked again and the next one after them', () {
    return _atTen((at) async {
      final grid = _Grid((http) {
        http
          ..give('films.test movie/top', [_unreadable, ...entriesOf(2)])
          ..give('films.test movie/top skip=3', _entries(['tt2', 'b1']))
          ..give('films.test movie/top skip=5', _entries(['b1', 'c1']));
      });
      await grid.settle();
      await grid.page();
      final before = grid.state.items;
      await grid.leave();

      at(30);
      grid.show();
      expect(grid.state.items, before, reason: 'at once');
      final shown = grid.state.generation;
      await grid.replaced(shown);
      expect(grid.http.asked.skip(2), [
        'films.test movie/top',
        'films.test movie/top skip=3',
      ]);
      expect(grid.state.items, before);
      expect(
        (grid.kept?.sent, grid.kept?.fetchedAt),
        (5, _ten.add(const Duration(minutes: 30))),
      );
      await grid.page();
      expect(grid.http.asked.last, 'films.test movie/top skip=5');
      expect(grid.ids, ['tt1', 'tt2', 'b1', 'c1']);
    });
  });

  test('switched off or removed while its grid shows, the add-on is asked no '
      'more and the grid says so; put back, its list loads again', () async {
    final grid = _Grid((http) {
      http
        ..give('films.test movie/top', entriesOf(3))
        ..hold('films.test movie/top skip=3');
    });
    await grid.settle();
    grid.controller.loadMore();
    await pumpEventQueue();
    final next = grid.http.last('films.test movie/top skip=3');
    expect(next.waiting, isTrue);

    for (final gone in [
      [_films(enabled: false), _other],
      [_other],
    ]) {
      grid.rig.register(gone);
      await grid.until((state) => state.phase == GridPhase.unavailable);
      expect(grid.state.items, isEmpty);
      expect(grid.kept, isNull);
      expect(next.cancelled, isTrue);

      grid.rig.register([_films(), _other]);
      await grid.until((state) => state.phase == GridPhase.loaded);
      expect(grid.ids, hasLength(3));
    }
  });
}
