// Plan 3S (Task 3S-8; decisions 14, 17 and 20 to 22): the add-ons' catalogs as
// Explore's Stremio page shows them, exploreCatalogsProvider:
// - each catalog is a row, asked once its slot is built and given up when the
//   slot goes; shown, empty, or failed with the reason, and the host when a
//   site wants a check; landscape by its first title; 24 rows hold titles;
// - the hero rides on the first row that has titles, and waits for an earlier
//   one that loads;
// - an add-on that is switched off, removed, moved or added changes its own
//   rows alone;
// - nothing is asked while Explore is left; the return asks what was cut, and
//   what is 30 minutes old; a pull asks every row in view past what is kept,
//   and what shows stays meanwhile; a critical memory warning lets the titles
//   go.
//
// Every case is over a real Stremio runtime and a faked HTTP port
// (stremio_catalog_fakes.dart). The add-ons, their addresses and the key in
// them, and the titles are made up. Time is package:clock's, moved by the case.
import 'package:clock/clock.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show MemoryPressureLevel, StremioTitle;
import 'package:sky_extensions/sky_extensions.dart'
    show CallScope, StremioAddon;
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/extensions/browsable_catalogs.dart';
import 'package:skystream/common/extensions/host_checks.dart';
import 'package:skystream/common/extensions/stremio_providers.dart'
    show stremioRuntimeProvider;
import 'package:skystream/common/home/home_feed.dart' show kHomeFeedMaxAge;
import 'package:skystream/common/lifecycle/memory_pressure.dart'
    show memoryPressureBusProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/explore/application/explore_catalogs.dart';

import '../../common/home/support/home_fakes.dart' show FakeHostChecks;
import '../../support/stremio_catalog_fakes.dart';
import '../../support/test_logging.dart' show testLogging;

/// The time, as every case reads it.
late DateTime _now;

/// A case, its time [_now]'s, with the log kept off the console.
void _case(String description, Future<void> Function() body) =>
    test(description, () async {
      _now = DateTime.utc(2026, 12, 22, 20);
      final printing = debugPrint;
      debugPrint = (String? message, {int? wrapWidth}) {};
      talker.cleanHistory();
      try {
        await withClock(Clock(() => _now), body);
      } finally {
        debugPrint = printing;
        talker.cleanHistory();
      }
    });

/// The add-on at [host] with films' catalogs of these [ids].
StremioAddon _addon(String host, List<String> ids) =>
    addonAt(host, catalogs: [for (final id in ids) catalogOf('movie', id)]);

/// What the row or the hero holds, by its titles' ids.
List<String> _idsOf(List<BrowseItem> items) => [
  for (final item in items) (item.target as StremioTitle).id,
];

/// Waits until [done] holds, for at most 10 s.
Future<void> _until(bool Function() done) async {
  final deadline = DateTime.now().add(const Duration(seconds: 10));
  while (!done()) {
    if (DateTime.now().isAfter(deadline)) fail('timed out waiting');
    await Future<void>.delayed(Duration.zero);
  }
}

/// Explore in Stremio mode, as its page drives it: the catalogs watched while
/// it shows, and told of the slots it builds. A row is named by its catalog's
/// id, which a case uses once.
final class _Page {
  _Page(List<StremioAddon> addons) : _addons = addons {
    rig.container.listen<ExploreCatalogsState>(
      exploreCatalogsProvider,
      (_, next) => states.add(next),
      weak: true,
    );
  }

  final List<StremioAddon> _addons;
  final checks = FakeHostChecks();
  late final rig = CatalogRig(
    addons: _addons,
    overrides: [hostChecksProvider.overrideWithValue(checks)],
  );
  FakeCatalogHttp get http => rig.http;

  /// Each state given, in order.
  final states = <ExploreCatalogsState>[];
  ProviderSubscription<ExploreCatalogsState>? _listener;

  late final ExploreCatalogs feed = rig.container.read(
    exploreCatalogsProvider.notifier,
  );

  /// Explore shows, and what it finds at once.
  Future<ExploreCatalogsState> show() async {
    final listener = _listener = rig.container.listen(
      exploreCatalogsProvider,
      (_, _) {},
    );
    final found = listener.read();
    if (states.isEmpty) states.add(found);
    await pumpEventQueue();
    return found;
  }

  /// Explore is left, or a page covers it.
  Future<void> leave() async {
    _listener?.close();
    _listener = null;
    await pumpEventQueue();
  }

  ExploreCatalogsState get state => states.last;

  CatalogRow row(String id) =>
      state.rows.singleWhere((row) => row.catalog.catalog.id == id);

  List<BrowseItem> titles(String id) => (row(id).load as CatalogRowShown).items;

  /// Slots are built for the rows [ids].
  void build(List<String> ids) {
    for (final id in ids) {
      feed.slotBuilt(row(id).id);
    }
  }

  /// A slot of each of the rows [ids] goes.
  void go(List<String> ids) {
    for (final id in ids) {
      feed.slotGone(row(id).id);
    }
  }

  /// Each row in order, `<id> <what it shows>`.
  List<String> get rows => _rowsOf(state);

  /// The row the hero rides on and its titles' ids; or that it waits, or has
  /// none.
  String get hero => switch (state.hero) {
    CatalogHeroWaiting() => 'waiting',
    CatalogHeroNone() => 'none',
    CatalogHeroShown(:final catalog, :final slides) =>
      '${catalog.catalog.id}: ${_idsOf(slides).join(' ')}',
  };

  /// [check] is its host's now, the only one it has, as the clearance keeps
  /// them and tells of each change.
  void file(HostCheck check) {
    checks
      ..checks.removeWhere((kept) => kept.host == check.host)
      ..checks.add(check)
      ..emit();
  }

  /// Waits until every one of [rows] reads so.
  Future<void> until(List<String> rows) =>
      _until(() => rows.every(this.rows.contains));
}

/// A site's check at [host], met now, or [before] that, by a request of the
/// add-on at [addon], else at [host] itself.
HostCheck _check(
  String host,
  HostCheckState state, {
  Duration before = Duration.zero,
  String? addon,
}) {
  final met = _now.subtract(before);
  return HostCheck(
    host: host,
    state: state,
    since: met,
    metAt: met,
    sources: {'stremio:${addon ?? host}'},
  );
}

List<String> _rowsOf(ExploreCatalogsState state) => [
  for (final row in state.rows)
    '${row.catalog.catalog.id} ${switch (row.load) {
      CatalogRowIdle() => 'idle',
      CatalogRowLoading() => 'loading',
      CatalogRowShown(:final items) => 'shown ${items.length}',
      CatalogRowEmpty() => 'empty',
      CatalogRowFailed(:final reason) => 'failed ${reason.name}',
    }}',
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('a row', () {
    _case("is there for each catalog, in the add-ons' order, and asks once its "
        'slot is built', () async {
      final page = _Page([
        _addon('a.test', ['one', 'two']),
        _addon('b.test', ['three']),
      ]);
      page.http.hold('a.test movie/two');
      await page.show();
      expect(page.rows, ['one idle', 'two idle', 'three idle']);
      expect(page.http.asked, isEmpty);

      page.build(['two']);
      await page.until(['two loading']);
      expect(page.rows, ['one idle', 'two loading', 'three idle']);
      page.build(['two']);
      page.http.last('a.test movie/two').answer(entriesOf(3));
      await page.until(['two shown 3']);
      expect(page.http.asked, ['a.test movie/two']);
    });

    _case('holds the first 20 titles, each once', () async {
      final page = _Page([
        _addon('a.test', ['one']),
      ]);
      page.http.give('a.test movie/one', [
        ...entriesOf(12),
        ...entriesOf(12),
        // One id may be a film's and a series'.
        entryOf('tt1', {'type': 'series'}),
        ...entriesOf(30),
      ]);
      await page.show();
      page.build(['one']);
      await page.until(['one shown 20']);
      expect(_idsOf(page.titles('one')), [
        for (var at = 1; at <= 12; at++) 'tt$at',
        'tt1',
        for (var at = 13; at <= 19; at++) 'tt$at',
      ]);
    });

    _case('is empty, or failed with its reason, and the host when a site wants '
        'a check', () async {
      final page = _Page([
        _addon('a.test', ['none', 'unusable', 'out', 'check', 'refused']),
      ]);
      page.http
        ..give('a.test movie/unusable', [
          {'type': 'movie'},
        ])
        ..fail('a.test movie/out')
        ..wantCheck('a.test movie/check')
        ..refuse('a.test movie/refused', 500);
      await page.show();
      page
        ..file(_check('a.test', HostCheckState.needsPerson))
        ..build(['none', 'unusable', 'out', 'check', 'refused']);
      await page.until([
        'none empty',
        'unusable empty',
        'out failed offline',
        'check failed needsCheck',
        'refused failed other',
      ]);
      expect((page.row('check').load as CatalogRowFailed).host, 'a.test');
      expect((page.row('out').load as CatalogRowFailed).host, isNull);
    });

    _case('is landscape when its first title is', () async {
      final page = _Page([
        _addon('a.test', ['wide', 'mixed']),
      ]);
      page.http
        ..give('a.test movie/wide', [
          entryOf('tt1', {'posterShape': 'landscape'}),
          entryOf('tt2'),
        ])
        ..give('a.test movie/mixed', [
          entryOf('tt1'),
          entryOf('tt2', {'posterShape': 'landscape'}),
        ]);
      await page.show();
      expect(page.row('wide').landscape, isFalse);
      page.build(['wide', 'mixed']);
      await page.until(['wide shown 2', 'mixed shown 2']);
      expect(page.row('wide').landscape, isTrue);
      expect(page.row('mixed').landscape, isFalse);
    });

    _case('gives its call up when its last slot goes, and asks again when one '
        'comes back', () async {
      final page = _Page([
        _addon('a.test', ['one']),
      ]);
      const one = 'a.test movie/one';
      page.http.hold(one);
      await page.show();
      page.build(['one']);
      await _until(() => page.http.count(one) == 1);

      // The slot moves: the new one is built before the old one goes, or
      // after it in the same turn.
      page
        ..build(['one'])
        ..go(['one'])
        ..go(['one'])
        ..build(['one']);
      await pumpEventQueue();
      expect(page.http.count(one), 1);
      expect(page.http.last(one).cancelled, isFalse);

      // Or the old one goes frames later.
      page.build(['one']);
      await pumpEventQueue();
      page.go(['one']);
      await pumpEventQueue();
      expect(page.rows, ['one loading']);
      expect(page.http.last(one).cancelled, isFalse);

      page.go(['one']);
      await page.until(['one idle']);
      expect(page.http.last(one).cancelled, isTrue);

      page.build(['one']);
      await _until(() => page.http.count(one) == 2);
      page.http.last(one).answer(entriesOf(2));
      await page.until(['one shown 2']);
    });

    _case('keeps its titles while 24 rows or fewer have some; past that the '
        'one longest out of view lets go, and is asked again when it is '
        'back', () async {
      final ids = [for (var at = 1; at <= 30; at++) 'c$at'];
      final page = _Page([_addon('a.test', ids)]);
      for (final id in ids) {
        page.http.give('a.test movie/$id', [
          entryOf('tt-$id', {
            'poster': 'https://img.test/$id.jpg',
            'posterShape': 'landscape',
          }),
        ]);
      }
      await page.show();
      // The hero rides on the first row, and two others stay in view.
      page
        ..feed.wantHero()
        ..build(['c2', 'c3']);
      const kept = ['c1 shown 1', 'c2 shown 1', 'c3 shown 1'];
      await page.until(kept);
      final before = page.states.length;
      for (final id in ids.skip(3)) {
        page.build([id]);
        await page.until(['$id shown 1']);
        page.go([id]);
      }
      const let = ['c4', 'c5', 'c6', 'c7', 'c8', 'c9'];
      expect(page.rows, [
        for (final id in ids) let.contains(id) ? '$id idle' : '$id shown 1',
      ]);
      expect(
        page.states.skip(before).map((state) => _rowsOf(state).sublist(0, 3)),
        everyElement(kept),
      );
      expect(page.row('c4').landscape, isTrue);

      // Built before any other, c2 was in view until now.
      final asked = page.http.asked.length;
      page
        ..go(['c2'])
        ..build(['c4']);
      await page.until(['c4 shown 1', 'c10 idle']);
      expect(page.rows[1], 'c2 shown 1');
      expect(page.http.asked, hasLength(asked), reason: 'kept by the runtime');
    });

    _case('is asked again once it is 30 minutes old and its slot is built, and '
        'shows what it has meanwhile', () async {
      final page = _Page([
        _addon('a.test', ['one']),
      ]);
      const one = 'a.test movie/one';
      page.http.give(one, entriesOf(1));
      await page.show();
      page.build(['one']);
      await page.until(['one shown 1']);
      page.go(['one']);

      _now = _now.add(kHomeFeedMaxAge - const Duration(milliseconds: 1));
      page.build(['one']);
      await pumpEventQueue();
      expect(page.http.count(one), 1);
      page.go(['one']);

      _now = _now.add(const Duration(milliseconds: 1));
      page.http.hold(one);
      page.build(['one']);
      await _until(() => page.http.count(one) == 2);
      expect(page.rows, ['one shown 1']);

      // Given up as its slot goes, it is still old.
      page.go(['one']);
      await pumpEventQueue();
      expect(page.http.last(one).cancelled, isTrue);
      expect(page.rows, ['one shown 1']);
      page.build(['one']);
      await _until(() => page.http.count(one) == 3);
      page.http.last(one).answer(entriesOf(2));
      await page.until(['one shown 2']);
      expect(page.states.map((state) => _rowsOf(state).single).toSet(), {
        'one idle',
        'one loading',
        'one shown 1',
        'one shown 2',
      });
    });

    _case('that is empty asks nothing more until its answer is 30 minutes old, '
        'or a refresh was made', () async {
      final page = _Page([
        _addon('a.test', ['one']),
      ]);
      const one = 'a.test movie/one';
      await page.show();
      page.build(['one']);
      await page.until(['one empty']);

      // The runtime keeps the answer for less than that: an ask would show.
      _now = _now.add(kHomeFeedMaxAge - const Duration(milliseconds: 1));
      page
        ..go(['one'])
        ..build(['one']);
      await page.leave();
      await page.show();
      expect(page.http.count(one), 1);

      await page.leave();
      _now = _now.add(const Duration(milliseconds: 1));
      await page.show();
      await _until(() => page.http.count(one) == 2);
      await pumpEventQueue();
      expect(page.rows, ['one empty']);

      page.go(['one']);
      await page.feed.refresh();
      expect(page.http.count(one), 2);
      page.http.give(one, entriesOf(1));
      page.build(['one']);
      await page.until(['one shown 1']);
    });
  });

  group('the hero', () {
    _case('rides on the first row that has titles: seven of them, those with a '
        'background first, and none without a picture', () async {
      final page = _Page([
        _addon('a.test', ['one']),
      ]);
      Map<String, Object?> wide(String id) =>
          entryOf(id, {'background': 'https://img.test/$id.jpg'});
      Map<String, Object?> tall(String id) =>
          entryOf(id, {'poster': 'https://img.test/$id.jpg'});
      page.http.give('a.test movie/one', [
        tall('p1'),
        entryOf('bare'),
        for (var at = 1; at <= 5; at++) wide('w$at'),
        tall('p2'),
        tall('p3'),
      ]);
      await page.show();
      expect(page.hero, 'waiting');
      page.feed.wantHero();
      await _until(() => page.hero != 'waiting');
      expect(page.hero, 'one: w1 w2 w3 w4 w5 p1 p2');
      expect(
        (page.state.hero as CatalogHeroShown).catalog,
        page.row('one').catalog,
      );
    });

    _case('waits for an earlier row that loads', () async {
      final page = _Page([
        _addon('a.test', ['one', 'two']),
      ]);
      page.http
        ..hold('a.test movie/one')
        ..give('a.test movie/two', entriesOf(1, prefix: 'two'));
      await page.show();
      page.feed.wantHero();
      page.build(['one', 'two']);
      await page.until(['one loading', 'two shown 1']);
      await pumpEventQueue();
      expect(page.hero, 'waiting');
      page.http.last('a.test movie/one').answer(entriesOf(1, prefix: 'one'));
      await _until(() => page.hero != 'waiting');
      expect(page.hero, 'one: one1');
    });

    _case(
      'passes over a row that is empty, has no picture or has failed, and '
      'asks the next itself, but none of an add-on that has failed',
      () async {
        final page = _Page([
          _addon('a.test', ['empty', 'bare', 'failed', 'same']),
          _addon('b.test', ['next', 'last']),
        ]);
        page.http
          ..give('a.test movie/bare', [entryOf('tt1')])
          ..fail('a.test movie/failed')
          ..give('b.test movie/next', entriesOf(1, prefix: 'next'));
        await page.show();
        page.feed.wantHero();
        await _until(() => page.hero != 'waiting');
        expect(page.hero, 'next: next1');
        expect(page.http.asked, [
          'a.test movie/empty',
          'a.test movie/bare',
          'a.test movie/failed',
          'b.test movie/next',
        ]);
      },
    );

    _case('is none when no row has titles, until one that failed is asked '
        "again; the page's Retry waits for it anew", () async {
      final page = _Page([
        _addon('a.test', ['one', 'two']),
      ]);
      page.http.fail('a.test movie/two');
      await page.show();
      page.feed.wantHero();
      page.build(['one', 'two']);
      await _until(() => page.hero == 'none');

      page.http.hold('a.test movie/two');
      page.feed.retry();
      await _until(() => page.hero == 'waiting');
      page.http.last('a.test movie/two').fail();
      await _until(() => page.hero == 'none');

      page.http.give('a.test movie/two', entriesOf(1));
      page.feed.retryRow(page.row('two').id);
      await _until(() => page.hero == 'two: tt1');
    });

    _case("is a row's first titles as they are when no title has a picture, "
        'however many rows there are, and has asked each once', () async {
      final ids = [for (var at = 1; at <= 30; at++) 'c$at'];
      final page = _Page([_addon('a.test', ids)]);
      for (final id in ids) {
        page.http.give('a.test movie/$id', [
          for (var at = 1; at <= 9; at++) entryOf('$id-$at'),
        ]);
      }
      await page.show();
      page
        ..build(['c1', 'c2'])
        ..feed.wantHero();
      await _until(() => page.hero != 'waiting');
      expect(
        page.hero,
        'c1: ${[for (var at = 1; at <= 7; at++) 'c1-$at'].join(' ')}',
      );
      expect(page.http.asked.toSet(), {
        for (final id in ids) 'a.test movie/$id',
      });
      expect(page.http.asked, hasLength(ids.length));

      // It stays while other rows come and go, and asks for none again.
      page
        ..go(['c2'])
        ..build(['c30']);
      await pumpEventQueue();
      expect(page.hero, startsWith('c1: '));
      expect(page.http.asked, hasLength(ids.length));
    });

    _case('without a picture gives way to a row that gets one later, and asks '
        'for none itself then', () async {
      final page = _Page([
        _addon('a.test', ['bad', 'plain', 'late']),
        _addon('b.test', ['more']),
      ]);
      page.http
        ..fail('a.test movie/bad')
        ..give('a.test movie/plain', [entryOf('plain1')])
        ..give('b.test movie/more', [entryOf('more1')])
        ..hold('a.test movie/late');
      await page.show();
      page
        ..build(['bad', 'plain'])
        ..feed.wantHero();
      await _until(() => page.hero != 'waiting');
      expect(page.hero, 'plain: plain1');

      final asked = page.http.asked.length;
      page.build(['late']);
      await page.until(['late loading']);
      await pumpEventQueue();
      expect(page.hero, 'plain: plain1');
      page.http.last('a.test movie/late').answer(entriesOf(1, prefix: 'late'));
      await _until(() => page.hero == 'late: late1');
      expect(page.http.asked, hasLength(asked + 1));
    });

    _case('comes with the first row that has titles later, when there was '
        'none, and asks for none itself then', () async {
      final page = _Page([
        _addon('a.test', ['bad', 'unbuilt', 'late', 'later']),
      ]);
      page.http
        ..fail('a.test movie/bad')
        ..give('a.test movie/unbuilt', entriesOf(1, prefix: 'unbuilt'))
        ..hold('a.test movie/late')
        ..give('a.test movie/later', entriesOf(1, prefix: 'later'));
      await page.show();
      page.feed.wantHero();
      await _until(() => page.hero == 'none');
      expect(page.http.asked, ['a.test movie/bad']);

      page.build(['late', 'later']);
      await page.until(['late loading', 'later shown 1']);
      await pumpEventQueue();
      expect(page.hero, 'none');
      page.http.last('a.test movie/late').answer(entriesOf(1, prefix: 'late'));
      await _until(() => page.hero == 'late: late1');
      expect(page.http.count('a.test movie/unbuilt'), 0);
    });

    _case('comes when the row that held it back loses its slot', () async {
      final page = _Page([
        _addon('a.test', ['one', 'two']),
      ]);
      page.http
        ..fail('a.test movie/one')
        ..fail('a.test movie/two');
      await page.show();
      page
        ..build(['one', 'two'])
        ..feed.wantHero();
      await _until(() => page.hero == 'none');

      page.http
        ..hold('a.test movie/one')
        ..give('a.test movie/two', entriesOf(1));
      page.feed
        ..retryRow(page.row('one').id)
        ..retryRow(page.row('two').id);
      await page.until(['one loading', 'two shown 1']);
      await pumpEventQueue();
      expect(page.hero, 'none');
      page.go(['one']);
      await _until(() => page.hero == 'two: tt1');
    });

    _case('waits for a row that loads, also of an add-on that has '
        'failed', () async {
      const a1 = 'a.test movie/a1';
      const a2 = 'a.test movie/a2';
      final page = _Page([
        _addon('a.test', ['a1', 'a2']),
        _addon('b.test', ['b1']),
      ]);
      page.http
        ..hold(a1)
        ..hold(a2)
        ..give('b.test movie/b1', entriesOf(1));
      await page.show();
      page
        ..build(['a1', 'a2', 'b1'])
        ..feed.wantHero();
      await page.until(['a1 loading', 'a2 loading', 'b1 shown 1']);
      page.http.last(a1).fail();
      await page.until(['a1 failed offline']);
      await pumpEventQueue();
      expect(page.hero, 'waiting');

      page.http.last(a2).answer(entriesOf(1, prefix: 'a2'));
      await _until(() => page.hero == 'a2: a21');
      expect({
        for (final state in page.states) state.hero.runtimeType,
      }, isNot(contains(CatalogHeroNone)));
    });

    _case('keeps the call of the row it waits for, whose slot goes', () async {
      final page = _Page([
        _addon('a.test', ['one']),
      ]);
      page.http.hold('a.test movie/one');
      await page.show();
      page.build(['one']);
      page.feed.wantHero();
      await _until(() => page.http.asks.isNotEmpty);
      page.go(['one']);
      await pumpEventQueue();
      final ask = page.http.asks.single;
      expect(ask.cancelled, isFalse);
      ask.answer(entriesOf(1));
      await _until(() => page.hero == 'one: tt1');
    });

    _case('gives up the call of a row it no longer waits for, when that has '
        'no slot', () async {
      final a = _addon('a.test', ['one']);
      final b = _addon('b.test', ['two']);
      final page = _Page([a, b]);
      page.http
        ..hold('a.test movie/one')
        ..give('b.test movie/two', entriesOf(1, prefix: 'two'));
      await page.show();
      page.build(['two']);
      page.feed.wantHero();
      await page.until(['one loading', 'two shown 1']);
      expect(page.hero, 'waiting');

      page.rig.register([b, a]);
      await _until(() => page.hero == 'two: two1');
      await pumpEventQueue();
      expect(page.http.last('a.test movie/one').cancelled, isTrue);
      expect(page.rows, ['two shown 1', 'one idle']);
    });

    _case('stays on its row when an earlier one comes back, and moves there at '
        'a refresh', () async {
      final page = _Page([
        _addon('a.test', ['one']),
        _addon('b.test', ['two']),
      ]);
      page.http
        ..fail('a.test movie/one')
        ..give('b.test movie/two', entriesOf(1, prefix: 'two'));
      await page.show();
      page.build(['one', 'two']);
      page.feed.wantHero();
      await _until(() => page.hero == 'two: two1');

      page.http.give('a.test movie/one', entriesOf(1, prefix: 'one'));
      page.feed.retryRow(page.row('one').id);
      await page.until(['one shown 1']);
      await pumpEventQueue();
      expect(page.hero, 'two: two1');

      await page.feed.refresh();
      await _until(() => page.hero == 'one: one1');
    });
  });

  group('while rows show, an add-on that is', () {
    _case('switched off or removed takes its rows and their calls with it, and '
        'the hero moves on', () async {
      final a = _addon('a.test', ['one', 'two']);
      final b = _addon('b.test', ['three']);
      final page = _Page([a, b]);
      page.http
        ..give('a.test movie/one', entriesOf(1, prefix: 'one'))
        ..hold('a.test movie/two')
        ..give('b.test movie/three', entriesOf(1, prefix: 'three'));
      await page.show();
      page
        ..build(['one', 'two', 'three'])
        ..feed.wantHero();
      await page.until(['one shown 1', 'two loading', 'three shown 1']);
      expect(page.hero, 'one: one1');

      page.rig.register([
        StremioAddon(
          id: a.id,
          manifestUrl: a.manifestUrl,
          manifest: a.manifest,
          enabled: false,
        ),
        b,
      ]);
      await _until(() => page.rows.length == 1);
      expect(page.rows, ['three shown 1']);
      expect(page.hero, 'three: three1');
      await pumpEventQueue();
      expect(page.http.last('a.test movie/two').cancelled, isTrue);
      expect(page.http.asked, hasLength(3));

      page.rig.register(const []);
      await _until(() => page.rows.isEmpty);
      expect(page.hero, 'none');
    });

    _case('removed takes the hero that rides on its row with it, and the page '
        'waits for the next', () async {
      final b = _addon('b.test', ['two']);
      final page = _Page([
        _addon('a.test', ['one']),
        b,
      ]);
      page.http
        ..give('a.test movie/one', entriesOf(1, prefix: 'one'))
        ..hold('b.test movie/two');
      await page.show();
      page.feed.wantHero();
      await _until(() => page.hero == 'one: one1');

      page.rig.register([b]);
      await page.until(['two loading']);
      expect(page.hero, 'waiting');
      page.http.last('b.test movie/two').answer(entriesOf(1, prefix: 'two'));
      await _until(() => page.hero == 'two: two1');
    });

    _case('moved moves its rows with their titles and calls, and asks nothing '
        'again', () async {
      final a = _addon('a.test', ['one', 'two']);
      final b = _addon('b.test', ['three']);
      final page = _Page([a, b]);
      page.http
        ..give('a.test movie/one', entriesOf(1))
        ..hold('a.test movie/two')
        ..give('b.test movie/three', entriesOf(1));
      await page.show();
      page.build(['one', 'two', 'three']);
      await page.until(['one shown 1', 'two loading', 'three shown 1']);

      page.rig.register([b, a]);
      await _until(() => page.rows.first.startsWith('three'));
      expect(page.rows, ['three shown 1', 'one shown 1', 'two loading']);
      await pumpEventQueue();
      expect(page.http.asked, hasLength(3));
      page.http.last('a.test movie/two').answer(entriesOf(2));
      await page.until(['two shown 2']);
    });

    _case('added adds its rows where it stands, asked as their slots are '
        'built', () async {
      final a = _addon('a.test', ['one']);
      final page = _Page([a]);
      page.http
        ..give('a.test movie/one', entriesOf(1))
        ..give('new.test movie/zero', entriesOf(2));
      await page.show();
      page.build(['one']);
      await page.until(['one shown 1']);

      page.rig.register([
        _addon('new.test', ['zero']),
        a,
      ]);
      await _until(() => page.rows.length == 2);
      await pumpEventQueue();
      expect(page.rows, ['zero idle', 'one shown 1']);
      page.build(['zero']);
      await page.until(['zero shown 2']);
      expect(page.http.count('a.test movie/one'), 1);
    });

    _case('updated with another name for a catalog shows it over the titles '
        'that are there', () async {
      StremioAddon named(String name) =>
          addonAt('a.test', catalogs: [catalogOf('movie', 'one', name: name)]);
      final page = _Page([named('Old')]);
      page.http.give('a.test movie/one', entriesOf(2));
      await page.show();
      page.build(['one']);
      await page.until(['one shown 2']);

      page.rig.register([named('New')]);
      await _until(() => page.row('one').catalog.catalog.name == 'New');
      expect(page.rows, ['one shown 2']);
      expect(page.http.asks, hasLength(1));
    });

    _case('still registering is not "no add-ons", and the first one brings '
        'the hero', () async {
      final page = _Page(const []);
      page.rig.view(pending: ['a.test']);
      await page.show();
      page.feed.wantHero();
      await pumpEventQueue();
      expect(page.state.catalogs, const BrowsableCatalogsWaiting());
      expect(page.hero, 'waiting');

      page.rig.view();
      await _until(() => page.state.catalogs is BrowsableCatalogsListed);
      expect(page.rows, isEmpty);
      expect(page.hero, 'none');

      page.http.hold('a.test movie/one');
      page.rig.register([
        _addon('a.test', ['one']),
      ]);
      await page.until(['one loading']);
      expect(page.hero, 'waiting');
      page.http.last('a.test movie/one').answer(entriesOf(1));
      await _until(() => page.hero == 'one: tt1');
    });

    _case('handed to a runtime that is built again keeps its rows, and a call '
        'the old one ended is made again', () async {
      final a = _addon('a.test', ['one', 'two']);
      final page = _Page([a]);
      page.http
        ..give('a.test movie/one', entriesOf(1))
        ..hold('a.test movie/two');
      await page.show();
      page.build(['one', 'two']);
      await page.until(['one shown 1', 'two loading']);

      page.rig.container.invalidate(stremioRuntimeProvider);
      page.rig.register([a]);
      await _until(() => page.http.count('a.test movie/two') == 2);
      expect(page.http.asks[1].cancelled, isTrue);
      page.http.last('a.test movie/two').answer(entriesOf(2));
      await page.until(['one shown 1', 'two shown 2']);
      expect(page.states.every((state) => state.rows.length == 2), isTrue);
    });

    _case('registering again with a runtime that is built again keeps its rows '
        'meanwhile, and is asked what was cut once it is back', () async {
      final a = _addon('a.test', ['one', 'two']);
      final page = _Page([a]);
      page.http
        ..give('a.test movie/one', entriesOf(1))
        ..hold('a.test movie/two');
      await page.show();
      page.build(['one', 'two']);
      await page.until(['one shown 1', 'two loading']);

      final container = page.rig.container..invalidate(stremioRuntimeProvider);
      page.rig.view(pending: ['a.test']);
      await _until(
        () =>
            container.read(browsableCatalogsProvider)
                is BrowsableCatalogsWaiting,
      );
      await pumpEventQueue();
      expect(page.rows, ['one shown 1', 'two idle']);

      page.rig.register([a]);
      await _until(() => page.http.count('a.test movie/two') == 2);
      page.http.last('a.test movie/two').answer(entriesOf(2));
      await page.until(['one shown 1', 'two shown 2']);
      expect(page.http.count('a.test movie/one'), 1);
      expect(page.states.every((state) => state.rows.length == 2), isTrue);
    });
  });

  group('when Explore is left', () {
    _case('every call ends and none is made; the return asks for the slots '
        'that are there', () async {
      final page = _Page([
        _addon('a.test', ['one', 'two', 'three', 'four']),
      ]);
      for (final id in ['one', 'two', 'three', 'four']) {
        page.http.hold('a.test movie/$id');
      }
      await page.show();
      page.build(['one', 'two']);
      page.feed.wantHero();
      await _until(() => page.http.asks.length == 2);
      await page.leave();
      expect(page.http.asks.every((ask) => ask.cancelled), isTrue);

      // The page is laid out again under the page that covers it, and
      // something reads the catalogs.
      page
        ..go(['two'])
        ..build(['three'])
        ..feed.retry();
      page.rig.container.read(exploreCatalogsProvider);
      await page.feed.refresh();
      await pumpEventQueue();
      expect(page.http.asks, hasLength(2));

      await page.show();
      await _until(() => page.http.asks.length == 4);
      await pumpEventQueue();
      expect(page.http.asked.skip(2), [
        'a.test movie/one',
        'a.test movie/three',
      ]);
      expect(page.rows, [
        'one loading',
        'two idle',
        'three loading',
        'four idle',
      ]);
    });

    _case('the return has the hero look on, with no slot there', () async {
      final page = _Page([
        _addon('a.test', ['one']),
      ]);
      page.http.hold('a.test movie/one');
      await page.show();
      page.feed.wantHero();
      await _until(() => page.http.asks.isNotEmpty);
      await page.leave();
      expect(page.http.asks.single.cancelled, isTrue);

      page.http.give('a.test movie/one', entriesOf(1));
      await page.show();
      await _until(() => page.hero == 'one: tt1');
    });

    _case(
      'an add-on that goes meanwhile is gone at once on the return',
      () async {
        final b = _addon('b.test', ['two']);
        final page = _Page([
          _addon('a.test', ['one']),
          b,
        ]);
        await page.show();
        await page.leave();
        page.rig.register([b]);
        await pumpEventQueue();
        expect(_rowsOf(await page.show()), ['two idle']);
      },
    );

    _case('the return asks a row in view that is 30 minutes old again, and so '
        "does the app's; another waits for its slot", () async {
      final page = _Page([
        _addon('a.test', ['one', 'two']),
      ]);
      page.http
        ..give('a.test movie/one', entriesOf(1))
        ..give('a.test movie/two', entriesOf(1));
      await page.show();
      page.build(['one', 'two']);
      await page.until(['one shown 1', 'two shown 1']);
      page.go(['two']);

      await page.leave();
      _now = _now.add(kHomeFeedMaxAge - const Duration(seconds: 1));
      await page.show();
      expect(page.http.asks, hasLength(2));
      await page.leave();
      _now = _now.add(const Duration(seconds: 1));
      page.http.give('a.test movie/one', entriesOf(2));
      await page.show();
      await page.until(['one shown 2', 'two shown 1']);
      expect(page.http.asked.skip(2), ['a.test movie/one']);

      // The app goes to the background, and comes back.
      final binding = WidgetsBinding.instance;
      addTearDown(() {
        if (binding.lifecycleState == AppLifecycleState.resumed) return;
        _comeBack.forEach(binding.handleAppLifecycleStateChanged);
      });
      _goAway.forEach(binding.handleAppLifecycleStateChanged);
      _now = _now.add(kHomeFeedMaxAge);
      page.http.give('a.test movie/one', entriesOf(3));
      _comeBack.forEach(binding.handleAppLifecycleStateChanged);
      await page.until(['one shown 3', 'two shown 1']);

      page.http.give('a.test movie/two', entriesOf(4));
      page.build(['two']);
      await page.until(['two shown 4']);
    });
  });

  group('a refresh', () {
    _case('asks every row in view past what is kept, and shows what it has '
        'until the answer lands', () async {
      final page = _Page([
        _addon('a.test', ['one', 'gone', 'away', 'idle']),
      ]);
      page.http
        ..give('a.test movie/one', entriesOf(1))
        ..give('a.test movie/away', entriesOf(1));
      await page.show();
      page
        ..build(['one', 'gone', 'away'])
        ..feed.wantHero();
      await page.until(['one shown 1', 'gone empty', 'away shown 1']);
      page.go(['away']);

      page.http
        ..hold('a.test movie/one')
        ..give('a.test movie/gone', entriesOf(2))
        ..give('a.test movie/away', entriesOf(2));
      final before = page.states.length;
      var done = false;
      final refresh = page.feed.refresh().then((_) => done = true);
      await page.until(['gone shown 2']);
      expect(page.rows, [
        'one shown 1',
        'gone shown 2',
        'away shown 1',
        'idle idle',
      ]);
      expect(page.hero, 'one: tt1');
      expect(done, isFalse);
      page.http.last('a.test movie/one').answer(entriesOf(3, prefix: 'new'));
      await refresh;
      await page.until(['one shown 3']);
      expect(page.hero, 'one: new1 new2 new3');
      expect(
        page.states.skip(before).expand(_rowsOf),
        everyElement(isNot(endsWith('loading'))),
      );

      // A row out of view is asked when its slot is next built, at any age.
      expect(page.http.count('a.test movie/away'), 1);
      page.build(['away']);
      await page.until(['away shown 2']);
    });

    _case("asks the hero's row too when that is out of view, and no other "
        'there', () async {
      final page = _Page([
        _addon('a.test', ['one', 'two']),
      ]);
      page.http
        ..give('a.test movie/one', entriesOf(1))
        ..give('a.test movie/two', entriesOf(1));
      await page.show();
      page.feed.wantHero();
      page.build(['two']);
      await page.until(['two shown 1']);
      await _until(() => page.hero == 'one: tt1');
      page.go(['two']);

      page.http.give('a.test movie/one', entriesOf(2, prefix: 'new'));
      await page.feed.refresh();
      await _until(() => page.hero == 'one: new1 new2');
      expect(page.http.count('a.test movie/two'), 1);
    });

    _case('that fails changes nothing that shows, and the row is asked again '
        'the next time', () async {
      final page = _Page([
        _addon('a.test', ['one', 'two', 'bad']),
      ]);
      page.http
        ..give('a.test movie/one', entriesOf(1))
        ..refuse('a.test movie/bad', 500);
      await page.show();
      page.build(['one', 'two', 'bad']);
      await page.until(['one shown 1', 'two empty', 'bad failed other']);

      for (final id in ['one', 'two', 'bad']) {
        page.http.fail('a.test movie/$id');
      }
      await page.feed.refresh();
      await page.until(['bad failed offline']);
      expect(page.rows, ['one shown 1', 'two empty', 'bad failed offline']);

      page.http.give('a.test movie/one', entriesOf(2));
      page
        ..go(['one'])
        ..build(['one']);
      await page.until(['one shown 2']);
    });

    _case('cancels what loads and asks for it anew, a failed row out of view '
        'when its slot is back', () async {
      final page = _Page([
        _addon('a.test', ['one', 'two']),
      ]);
      page.http
        ..hold('a.test movie/one')
        ..fail('a.test movie/two');
      await page.show();
      page.build(['one', 'two']);
      await page.until(['one loading', 'two failed offline']);
      page.go(['two']);

      final refresh = page.feed.refresh();
      await _until(() => page.http.count('a.test movie/one') == 2);
      expect(page.http.asks.first.cancelled, isTrue);
      expect(page.rows, ['one loading', 'two idle']);
      page.http.give('a.test movie/two', entriesOf(1));
      page.build(['two']);
      await page.until(['two shown 1']);

      // A page over Explore ends it too.
      await page.leave();
      await refresh;
    });

    _case("drops no other add-on's kept answers", () async {
      final other = addonAt(
        'other.test',
        catalogs: [
          catalogOf(
            'movie',
            'by-genre',
            extra: [
              {'name': 'genre', 'isRequired': true},
            ],
          ),
        ],
      );
      final page = _Page([
        _addon('a.test', ['one']),
        other,
      ]);
      Future<void> ask() => page.rig.runtime.catalogPage(
        other,
        other.manifest!.catalogs.single,
        extra: {'genre': 'Drama'},
        scope: CallScope(),
      );
      await page.show();
      page.build(['one']);
      await page.until(['one empty']);
      await ask();
      await page.feed.refresh();
      expect(page.http.count('a.test movie/one'), 2);
      await ask();
      expect(page.http.count('other.test movie/by-genre genre=Drama'), 1);
    });
  });

  group('asking again', () {
    _case("a failed row's Retry asks that row alone, and shows that it "
        'loads', () async {
      final page = _Page([
        _addon('a.test', ['one', 'two']),
      ]);
      page.http
        ..fail('a.test movie/one')
        ..fail('a.test movie/two');
      await page.show();
      page.build(['one', 'two']);
      await page.until(['one failed offline', 'two failed offline']);
      page.http.hold('a.test movie/one');
      page.feed.retryRow(page.row('one').id);
      await page.until(['one loading', 'two failed offline']);
      page.http.last('a.test movie/one').answer(entriesOf(1));
      await page.until(['one shown 1']);

      page.feed.retryRow(page.row('one').id);
      await pumpEventQueue();
      expect(page.http.asks, hasLength(3));
    });

    _case("the page's Retry asks the empty and the failed ones, past what is "
        'kept', () async {
      final page = _Page([
        _addon('a.test', ['one', 'two']),
        _addon('b.test', ['three']),
      ]);
      page.http
        ..fail('a.test movie/two')
        ..give('b.test movie/three', entriesOf(1));
      await page.show();
      page.build(['one', 'two', 'three']);
      await page.until(['one empty', 'two failed offline', 'three shown 1']);

      page.http
        ..give('a.test movie/one', entriesOf(1))
        ..give('a.test movie/two', entriesOf(1));
      page.feed.retry();
      await page.until(['one shown 1', 'two shown 1', 'three shown 1']);
      expect(page.http.count('b.test movie/three'), 1);
    });

    _case(
      "the page's Retry has the hero look again, with no slot built",
      () async {
        final page = _Page([
          _addon('a.test', ['one']),
        ]);
        page.http.fail('a.test movie/one');
        await page.show();
        page.feed.wantHero();
        await _until(() => page.hero == 'none');
        page.http.give('a.test movie/one', entriesOf(2));
        page.feed.retry();
        await _until(() => page.hero == 'one: tt1 tt2');
      },
    );

    _case("a site's check that clears asks its rows again", () async {
      final page = _Page([
        _addon('a.test', ['one', 'two']),
        _addon('b.test', ['three']),
      ]);
      for (final name in ['a.test movie/one', 'a.test movie/two']) {
        page.http.wantCheck(name);
      }
      page.http.wantCheck('b.test movie/three');
      await page.show();
      page
        ..file(_check('a.test', HostCheckState.needsPerson))
        ..file(_check('b.test', HostCheckState.needsPerson))
        ..build(['one', 'two', 'three']);
      await page.until([
        'one failed needsCheck',
        'two failed needsCheck',
        'three failed needsCheck',
      ]);
      page.go(['two']);

      page
        ..file(_check('a.test', HostCheckState.needsPerson))
        ..file(
          _check(
            'b.test',
            HostCheckState.cleared,
            before: const Duration(minutes: 1),
          ),
        );
      await pumpEventQueue();
      expect(page.http.asks, hasLength(3));

      page.http
        ..give('a.test movie/one', entriesOf(1))
        ..give('a.test movie/two', entriesOf(1));
      page.file(_check('a.test', HostCheckState.cleared));
      await page.until(['one shown 1', 'two idle', 'three failed needsCheck']);
      expect(page.http.asks, hasLength(4));

      page.build(['two']);
      await page.until(['two shown 1']);
      page.http.give('b.test movie/three', entriesOf(1));
      page.feed.retryRow(page.row('three').id);
      await page.until(['three shown 1']);
      expect(page.checks.listening, isFalse, reason: 'no row waits for one');
    });

    _case("the check of an add-on on a subdomain is its site's: the row holds "
        'that host, for Verify, and is asked again once it clears', () async {
      final page = _Page([
        _addon('addon.site.test', ['one']),
      ]);
      const one = 'addon.site.test movie/one';
      page.http.hold(one);
      await page.show();
      page.build(['one']);
      await _until(() => page.http.count(one) == 1);

      // Its request meets the check, then another add-on's one of its own.
      HostCheck own(HostCheckState state, {Duration before = Duration.zero}) =>
          _check('site.test', state, before: before, addon: 'addon.site.test');
      _now = _now.add(const Duration(seconds: 1));
      page.file(own(HostCheckState.checking));
      _now = _now.add(const Duration(seconds: 1));
      page.file(_check('other.test', HostCheckState.needsPerson));
      _now = _now.add(const Duration(seconds: 1));
      page.http.last(one).wantCheck();
      await page.until(['one failed needsCheck']);
      expect((page.row('one').load as CatalogRowFailed).host, 'site.test');

      page.http.give(one, entriesOf(2));
      page.file(_check('other.test', HostCheckState.cleared));
      await pumpEventQueue();
      expect(page.rows, ['one failed needsCheck']);
      page.file(
        own(HostCheckState.cleared, before: const Duration(seconds: 2)),
      );
      await page.until(['one shown 2']);
    });

    _case(
      'a check that has cleared by the time the row fails leaves it failed, '
      'with no host to verify, and Retry alone asks again',
      () async {
        final page = _Page([
          _addon('a.test', ['one']),
        ]);
        const one = 'a.test movie/one';
        page.http.hold(one);
        await page.show();
        page.build(['one']);
        await _until(() => page.http.count(one) == 1);

        _now = _now.add(const Duration(seconds: 1));
        page.file(_check('a.test', HostCheckState.cleared));
        page.http.last(one).wantCheck();
        await page.until(['one failed needsCheck']);
        expect((page.row('one').load as CatalogRowFailed).host, isNull);
        page.file(_check('a.test', HostCheckState.cleared));
        await pumpEventQueue();
        expect(page.rows, ['one failed needsCheck']);
        expect(page.http.count(one), 1);

        page.http.give(one, entriesOf(1));
        page.feed.retryRow(page.row('one').id);
        await page.until(['one shown 1']);
      },
    );
  });

  _case('a failed row that a refresh asks loads once it is asked again itself, '
      'by the one call, which ends with the page', () async {
    final page = _Page([
      _addon('a.test', ['one', 'two']),
    ]);
    const names = ['a.test movie/one', 'a.test movie/two'];
    names.forEach(page.http.wantCheck);
    await page.show();
    page
      ..file(_check('a.test', HostCheckState.needsPerson))
      ..build(['one', 'two'])
      ..feed.wantHero();
    await page.until(['one failed needsCheck', 'two failed needsCheck']);

    names.forEach(page.http.hold);
    final refresh = page.feed.refresh();
    await _until(() => page.http.asks.length == 4);
    expect(page.rows, ['one failed needsCheck', 'two failed needsCheck']);
    page.feed.retryRow(page.row('two').id);
    await page.until(['one failed needsCheck', 'two loading']);
    page.file(_check('a.test', HostCheckState.cleared));
    await page.until(['one loading', 'two loading']);
    expect(page.http.asks, hasLength(4));

    await page.leave();
    expect(page.http.asks.skip(2).every((ask) => ask.cancelled), isTrue);
    await refresh;
  });

  group('a critical memory warning', () {
    void warn(_Page page) => page.rig.container
        .read(memoryPressureBusProvider)
        .emit(MemoryPressureLevel.critical);

    Future<_Page> shown() async {
      final page = _Page([
        _addon('a.test', ['one', 'two', 'three']),
      ]);
      page.http
        ..give('a.test movie/one', [
          entryOf('tt1', {
            'poster': 'https://img.test/1.jpg',
            'posterShape': 'landscape',
          }),
        ])
        ..fail('a.test movie/three');
      await page.show();
      page
        ..build(['one', 'two', 'three'])
        ..feed.wantHero();
      await page.until(['one shown 1', 'two empty', 'three failed offline']);
      return page;
    }

    _case('lets the titles go while Explore is left, and the return asks for '
        'the slots that are there', () async {
      final page = await shown();
      await page.leave();
      warn(page);
      await pumpEventQueue();
      const dropped = ['one idle', 'two empty', 'three idle'];
      expect(page.rows, dropped);
      expect(page.row('one').landscape, isTrue);
      expect(page.hero, 'waiting');

      final asked = page.http.asks.length;
      await pumpEventQueue();
      expect(page.http.asks, hasLength(asked));
      expect(_rowsOf(await page.show()), dropped);
      await page.until(['one shown 1', 'two empty', 'three failed offline']);
      await _until(() => page.hero == 'one: tt1');
    });

    _case('waits for Explore to be left', () async {
      final page = await shown();
      warn(page);
      await pumpEventQueue();
      expect(page.rows, ['one shown 1', 'two empty', 'three failed offline']);
      await page.leave();
      expect(page.rows, ['one idle', 'two empty', 'three idle']);
    });

    _case("listens no more for a site's check", () async {
      final page = _Page([
        _addon('a.test', ['one']),
      ]);
      page.http.wantCheck('a.test movie/one');
      await page.show();
      page
        ..file(_check('a.test', HostCheckState.needsPerson))
        ..build(['one']);
      await page.until(['one failed needsCheck']);
      expect(page.checks.listening, isTrue);

      await page.leave();
      warn(page);
      await pumpEventQueue();
      expect(page.rows, ['one idle']);
      expect(page.checks.listening, isFalse);
    });
  });

  _case('no state is given once the provider is gone', () async {
    final page = _Page([
      _addon('a.test', ['one']),
    ]);
    page.http.hold('a.test movie/one');
    await page.show();
    // The row loads: that is given a microtask on.
    page.build(['one']);
    final given = page.states.length;
    page.rig.container.dispose();
    await pumpEventQueue();
    expect(page.states, hasLength(given));
  });

  testLogging('a slot tells that it goes as its widget is disposed, and the '
      'page shows what changes', (tester) async {
    final page = _Page([
      _addon('a.test', ['one', 'two']),
    ]);
    page.http.hold('a.test movie/one');
    Widget app(Widget child) => UncontrolledProviderScope(
      container: page.rig.container,
      child: Directionality(textDirection: TextDirection.ltr, child: child),
    );
    await tester.runAsync(() async {
      await tester.pumpWidget(app(const _Slots('one')));
      await _until(() => page.http.asks.isNotEmpty);
      await tester.pump();
      expect(find.text('one loading, two idle'), findsOneWidget);

      await tester.pumpWidget(app(const _Slots('two')));
      await _until(() => page.http.asks.length == 2);
      await tester.pump();
      expect(page.http.asks.first.cancelled, isTrue);
      await _until(() => page.rows.last == 'two empty');
      await tester.pump();
      expect(find.text('one idle, two empty'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await pumpEventQueue();
    });
  });

  _case('nothing it prints holds an address', () async {
    final page = _Page([
      addonAt(
        'a.test',
        name: 'At ${addonAddress('a.test')}',
        catalogs: [
          catalogOf('movie', 'one', name: addonAddress('a.test')),
          catalogOf('movie', 'two'),
          catalogOf('movie', 'three'),
          catalogOf('movie', 'four'),
        ],
      ),
    ]);
    page.http
      ..give('a.test movie/one', [
        entryOf('tt1', {'poster': addonAddress('a.test')}),
      ])
      ..wantCheck('a.test movie/three')
      ..hold('a.test movie/four');
    await page.show();
    page
      ..build(['one', 'two', 'three', 'four'])
      ..feed.wantHero();
    await page.until([
      'one shown 1',
      'two empty',
      'three failed needsCheck',
      'four loading',
    ]);
    await page.feed.refresh().timeout(Duration.zero, onTimeout: () {});
    await page.leave();
    await pumpEventQueue();
    final printed = [
      ...page.states,
      for (final state in page.states) state.hero,
      ...talker.history.map((line) => line.generateTextMessage()),
    ].join('\n');
    expect(printed, isNotEmpty);
    expect(printed.contains(kMadeUpAddonKey), isFalse);
  });
}

/// The platform's steps to the background, and back.
const _goAway = [
  AppLifecycleState.inactive,
  AppLifecycleState.hidden,
  AppLifecycleState.paused,
];
const _comeBack = [
  AppLifecycleState.hidden,
  AppLifecycleState.inactive,
  AppLifecycleState.resumed,
];

/// A page that shows what every row says, with one slot built, that of the row
/// [id]: it asks after the frame, as Explore's slots do, and tells that it
/// goes as it is disposed.
class _Slots extends ConsumerWidget {
  const _Slots(this.id);

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(exploreCatalogsProvider);
    final row = state.rows.singleWhere((row) => row.catalog.catalog.id == id);
    return Column(
      children: [
        Text(_rowsOf(state).join(', ')),
        _Slot(row.id, key: ValueKey(row.id)),
      ],
    );
  }
}

class _Slot extends ConsumerStatefulWidget {
  const _Slot(this.id, {super.key});

  final String id;

  @override
  ConsumerState<_Slot> createState() => _SlotState();
}

class _SlotState extends ConsumerState<_Slot> {
  late final ExploreCatalogs _feed;

  @override
  void initState() {
    super.initState();
    _feed = ref.read(exploreCatalogsProvider.notifier);
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _feed.slotBuilt(widget.id),
    );
  }

  @override
  void dispose() {
    _feed.slotGone(widget.id);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox();
}
