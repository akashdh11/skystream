// Plan 3I, Task 3I-6 (decisions 12 to 14; plan 3G's Ruling 3G-8): the bot
// checks of one query, followed by a class of its own that knows no page:
// - whose checks: every provider's that was asked, in the scope, met since the
//   submit, however its section stands;
// - a row a host, with the host check's own state, that stays for the query,
//   and its order, closed and open;
// - a person's Verify, one or all in turn, and across two queries;
// - the sections asked again once a host cleared, and how often;
// - a silenced host, and the word taken back.
//
// Each case holds the sections itself and says how they ended, as a fan-out
// would. What the class asks of the fan-out for real, and what Search makes
// of it, is search_results_test.dart's. The host checks are the shared fake,
// which answers since as the app's clearance does: a check counts from when it
// was last met, and one filed under cs3 for every CloudStream source.
//
// Every host, provider, address and token is made up. The address case
// compares the planted token as truth values alone, so that no failure
// prints it.
@Timeout(Duration(seconds: 60))
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/extensions/failure_reason.dart';
import 'package:skystream/common/extensions/host_checks.dart';
import 'package:skystream/common/extensions/search_fan_out.dart';
import 'package:skystream/common/extensions/search_sources.dart' show SearchHit;
import 'package:skystream/common/extensions/searchable_providers.dart';
import 'package:skystream/common/search/search_checks.dart';
import 'package:sky_core/sky_core.dart' show TmdbKind, TmdbTitle;

import '../../support/search_fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final a = skyEntry('com.made.up.alpha');
  final b = csEntry('plug-b', provider: 'Prov B');
  final c = skyEntry('com.made.up.gamma');
  final d = csEntry('plug-d', provider: 'Prov D');
  final addon = addonEntry('addon.test');

  group('its rows', () {
    test('a check met since the submit by a provider that was asked has a row, '
        'however its section stands', () {
      final search = _Search([a, b, c, d, addon])
        ..end(a, _none)
        ..end(b, _failed)
        ..end(c, _results)
        ..end(addon, _failed, failure: FailureReason.needsCheck);
      // d still searches.
      search.host.addAll([
        hostCheckOf('a.site.test', [a]),
        hostCheckOf('b.site.test', [b], state: HostCheckState.keepsAsking),
        hostCheckOf('c.site.test', [c], state: HostCheckState.checking),
        hostCheckOf('d.site.test', [d], state: HostCheckState.checking),
        hostCheckOf('addon.test', [addon]),
        // One met before the submit, and one of a provider the query didn't
        // ask.
        hostCheckOf('early.site.test', [a], minutes: -1),
        hostCheckOf('other.site.test', [skyEntry('com.made.up.other')]),
      ]);
      search.checks.follow();
      expect(search.checks.rows, [
        SearchCheck(
          host: 'a.site.test',
          state: HostCheckState.needsPerson,
          sectionIds: {a.id},
        ),
        SearchCheck(
          host: 'b.site.test',
          state: HostCheckState.keepsAsking,
          sectionIds: {b.id},
        ),
        SearchCheck(
          host: 'c.site.test',
          state: HostCheckState.checking,
          sectionIds: {c.id},
        ),
        SearchCheck(
          host: 'd.site.test',
          state: HostCheckState.checking,
          sectionIds: {d.id},
        ),
        SearchCheck(
          host: 'addon.test',
          state: HostCheckState.needsPerson,
          sectionIds: {addon.id},
        ),
      ]);
      expect(search.told, 1);
      // Read since the submit, for the sources of the providers asked alone.
      expect(search.host.readTimes, [checkQueryAt]);
      expect(search.host.readSources, [
        {
          for (final entry in [a, b, c, d, addon]) _sourceOf(entry),
        },
      ]);
      expect(search.asked, isEmpty);
    });

    test('a check that stood before the submit has its row, once a request of '
        "the query's met it", () {
      final search = _Search([a])..end(a, _failed);
      search.host.addAll([
        hostCheckOf('met.test', [a]).standing(since: _before),
        hostCheckOf('blocked.test', [
          a,
        ], state: HostCheckState.blocked).standing(since: _before),
      ]);
      search.checks.follow();
      expect(search.states, {
        'met.test': HostCheckState.needsPerson,
        'blocked.test': HostCheckState.blocked,
      });
    });

    test("each of a check's states is its row's", () async {
      final search = _Search([a])..checks.follow();
      final rows = <HostCheckState, SearchCheck?>{};
      for (final state in HostCheckState.values) {
        await search.meet([
          hostCheckOf(
            'site.test',
            [a],
            state: state,
            // The clearance keeps where a host was once sent.
            elsewhere: 'cdn.site.test',
            movedFrom: 'old.site.test',
            canUpdate: state == HostCheckState.outdated,
          ),
        ]);
        rows[state] = search.checks.rows.singleOrNull;
      }
      expect(
        {for (final entry in rows.entries) entry.key: entry.value?.state},
        {for (final state in HostCheckState.values) state: state},
      );
      for (final MapEntry(key: state, value: row) in rows.entries) {
        if (row == null) continue;
        expect(row.movedFrom, 'old.site.test');
        expect(row.canUpdate, state == HostCheckState.outdated);
        expect(
          row.elsewhere,
          state == HostCheckState.sentElsewhere ? 'cdn.site.test' : null,
          reason: state.name,
        );
        expect(
          row.wantsPerson,
          {
            HostCheckState.needsPerson,
            HostCheckState.stillNotCleared,
            HostCheckState.keepsAsking,
          }.contains(state),
          reason: state.name,
        );
        expect(
          row.pending,
          {HostCheckState.checking, HostCheckState.opening}.contains(state),
          reason: state.name,
        );
      }
    });

    test('a row names the providers whose own requests met the check; one '
        'CloudStream has no name for is one more, and names nobody', () {
      final beta = skyEntry('com.made.up.alpha', sub: 'beta');
      final search = _Search([a, beta, b, d, addon]);
      search.host.addAll([
        hostCheckOf('named.site.test', [beta, b, addon]),
        hostCheckOf('nameless.site.test', const [], nameless: true),
        hostCheckOf('both.site.test', [d], nameless: true),
      ]);
      search.checks.follow();
      expect(search.checks.rows, [
        SearchCheck(
          host: 'named.site.test',
          state: HostCheckState.needsPerson,
          sectionIds: {beta.id, b.id, addon.id},
        ),
        const SearchCheck(
          host: 'nameless.site.test',
          state: HostCheckState.needsPerson,
          nameless: true,
        ),
        SearchCheck(
          host: 'both.site.test',
          state: HostCheckState.needsPerson,
          sectionIds: {d.id},
          nameless: true,
        ),
      ]);
      // A nameless check may be any CloudStream provider's, and no other's.
      final sky = _Search([a, addon]);
      sky.host.addAll([hostCheckOf('x.test', const [], nameless: true)]);
      sky.checks.follow();
      expect(sky.checks.rows, isEmpty);
    });

    test('which sections a check may still bring titles to, and whose chip '
        'says so', () {
      final rows = [
        for (final (index, state) in HostCheckState.values.indexed)
          SearchCheck(
            host: 'h$index.test',
            state: state,
            sectionIds: {state.name},
          ),
        // A nameless check marks nobody.
        const SearchCheck(
          host: 'nameless.test',
          state: HostCheckState.checking,
          nameless: true,
        ),
      ];
      expect(searchSectionsUnderCheck(rows), {'checking', 'opening'});
      expect(searchSectionsAtCheck(rows), {
        'checking',
        'opening',
        'needsPerson',
        'stillNotCleared',
        'keepsAsking',
      });
      expect(searchSectionsUnderCheck(const []), isEmpty);
    });

    test('a host met twice stands once, by the check met last', () {
      final search = _Search([a]);
      search.host.addAll([
        hostCheckOf('site.test', [a], minutes: 5),
        hostCheckOf('site.test', [a], state: HostCheckState.blocked),
      ]);
      search.checks.follow();
      expect(search.states, {'site.test': HostCheckState.needsPerson});
    });

    test('the hosts stand in the order the query met them; as the rows open, '
        'those that need the person come first, and while they are open none '
        'moves', () async {
      final search = _Search([a, b, c])..checks.follow();
      await search.meet([
        hostCheckOf('1.test', [a], state: HostCheckState.blocked),
        hostCheckOf('2.test', [b]),
      ]);
      await search.meet([
        hostCheckOf('3.test', [a], state: HostCheckState.checking),
        hostCheckOf('4.test', [c], state: HostCheckState.stillNotCleared),
      ]);
      expect(search.hosts, ['1.test', '2.test', '3.test', '4.test']);
      expect(search.checks.open, isFalse);

      search.told = 0;
      search.checks.open = true;
      expect(search.checks.open, isTrue);
      expect(search.told, 1);
      expect(search.hosts, ['2.test', '4.test', '1.test', '3.test']);

      // 2 clears, 3 comes to need the person, and 5 is new: at the end.
      await search.meet([
        hostCheckOf('2.test', [b], state: HostCheckState.cleared),
        hostCheckOf('3.test', [a]),
        hostCheckOf('5.test', [a]),
      ]);
      expect(search.hosts, ['2.test', '4.test', '1.test', '3.test', '5.test']);
      // Opened again as it is open: nothing.
      search.told = 0;
      search.checks.open = true;
      expect(search.told, 0);

      // Closed, they stand as they were met; opened again, sorted anew.
      search.checks.open = false;
      expect(search.told, 1);
      expect(search.hosts, ['1.test', '2.test', '3.test', '4.test', '5.test']);
      search.checks.open = true;
      expect(search.hosts, ['3.test', '4.test', '5.test', '1.test', '2.test']);
    });

    test("a narrower scope shows its own sections' rows, and the others are "
        'back with a wider one', () {
      final search = _Search([a, b]);
      search.host.addAll([
        hostCheckOf('a.test', [a]),
        hostCheckOf('b.test', [b]),
      ]);
      search.checks
        ..follow()
        ..open = true;
      final all = [...search.sections];
      search.sections.removeLast();
      search.checks.sectionsChanged();
      expect(search.hosts, ['a.test']);
      search.sections
        ..clear()
        ..addAll(all);
      search.checks.sectionsChanged();
      expect(search.hosts, ['a.test', 'b.test']);
      expect(search.checks.open, isTrue);
    });

    test('a check shows its host, never an address', () {
      const token = 'made-up-3i6-token-4417';
      final secret = addonEntry('addon.test/$token');
      expect(secret.plugin.id.contains(token), isTrue, reason: 'its address');
      final search = _Search([secret]);
      search.host.addAll([
        hostCheckOf('addon.test', [secret]),
      ]);
      search.checks.follow();
      final row = search.checks.rows.single;
      expect(row.sectionIds.single == secret.id, isTrue, reason: 'its key');
      expect(
        row.toString() == 'SearchCheck(addon.test, needsPerson, sections: 1)',
        isTrue,
        reason: 'its text: its host, its state and a count',
      );
      // A host that came as an address is cut to its host in the text.
      const odd = SearchCheck(
        host: 'https://addon.test/$token/x',
        state: HostCheckState.needsPerson,
      );
      expect(odd.toString().contains(token), isFalse, reason: 'the token');
    });
  });

  group('its life', () {
    test('with no check met it holds an empty list and tells nobody', () async {
      final search = _Search([a, b])..checks.follow();
      search
        ..end(a, _none)
        ..end(b, _failed);
      await search.meet(const []);
      expect(search.checks.rows, isEmpty);
      expect(search.told, 0);
      expect(search.asked, isEmpty);
      // One listen, one read right after it, and one at the change: none as a
      // section ended.
      expect(search.host.log, ['listen', 'since', 'since']);
    });

    test('a section asked later is read for as it comes', () {
      final search = _Search([a])..checks.follow();
      search.host.addAll([
        hostCheckOf('b.test', [b]),
      ]);
      expect(search.checks.rows, isEmpty);
      search.sections.add(_section(b, _searching));
      search.checks.sectionsChanged();
      expect(search.host.readSources.last, {_sourceOf(a), _sourceOf(b)});
      expect(search.hosts, ['b.test']);
      expect(search.told, 1);
      // Its end asks for nothing new.
      final reads = search.host.readTimes.length;
      search.end(b, _none);
      expect(search.host.readTimes, hasLength(reads));
    });

    test('left, it listens no more and keeps its rows; back, it listens, then '
        'reads', () async {
      final search = _Search([a]);
      search.host.addAll([
        hostCheckOf('a.test', [a]),
      ]);
      // Before the page shows it, it reads nothing.
      search.end(a, _none);
      expect(search.host.log, isEmpty);
      search.checks
        ..follow()
        ..follow();
      expect(search.host.log, ['listen', 'since']);
      search.told = 0;
      search.checks.leave();
      expect(search.host.listening, 0);
      expect(search.told, 0);

      // Cleared meanwhile: heard by nobody, and nothing is asked again.
      await search.meet([
        hostCheckOf('a.test', [a], state: HostCheckState.cleared),
      ]);
      search.checks
        ..sectionsChanged()
        ..leave();
      expect(search.states, {'a.test': HostCheckState.needsPerson});
      expect(search.asked, isEmpty);
      expect(search.host.log, ['listen', 'since', 'cancel']);

      search.checks.follow();
      expect(search.host.log, ['listen', 'since', 'cancel', 'listen', 'since']);
      expect(search.states, {'a.test': HostCheckState.cleared});
      expect(search.asked, [a.id]);
    });

    test('ended, it follows, tells and asks nothing more', () async {
      final search = _Search([a]);
      search.host.addAll([
        hostCheckOf('a.test', [a]),
        hostCheckOf('b.test', [a]),
      ]);
      search
        ..end(a, _none)
        ..checks.follow();
      search.checks.open = true;
      final all = search.checks.verifyAll(stands: _stands);
      search
        ..checks.end()
        ..told = 0;
      expect(search.host.listening, 0);
      expect(search.checks.rows, isEmpty);
      expect(search.checks.open, isFalse);
      search.host
        ..put(hostCheckOf('a.test', [a], state: HostCheckState.cleared))
        ..answer('a.test', cleared: true);
      await all;
      search.checks
        ..follow()
        ..sectionsChanged()
        ..open = true
        ..unsilence('a.test')
        ..end();
      expect(await search.checks.verify('b.test'), isFalse);
      expect(search.host.verifyCalls, ['a.test']);
      expect(search.host.unsilenceCalls, isEmpty);
      expect(search.host.listening, 0);
      expect(search.told, 0);
      expect(search.asked, isEmpty);
      expect(search.checks.open, isFalse);
    });
  });

  group('asked again', () {
    test('a host that clears asks again each section that met its check and '
        'ended without titles, once; its row stays, and says so while they '
        'search', () async {
      final search = _Search([a, b, c, d, addon])
        ..end(a, _none)
        ..end(b, _failed)
        ..end(c, _results)
        ..end(d, _cutShort)
        ..end(addon, _none);
      search.host.addAll([
        hostCheckOf('site.test', [a, b, c, d], state: HostCheckState.checking),
      ]);
      search.checks.follow();
      expect(search.asked, isEmpty);
      await search.clear('site.test', at: 2);
      // Not c, which has titles, nor the add-on, which never met it.
      expect(search.asked, [a.id, b.id, d.id]);
      final row = search.checks.rows.single;
      expect(row.state, HostCheckState.cleared);
      expect(row.searchingAgain, isTrue);
      expect(row.sectionIds, {a.id, b.id, c.id, d.id});

      search
        ..end(a, _results)
        ..end(b, _failed);
      await search.meet(const []);
      expect(search.checks.rows.single.searchingAgain, isTrue);
      search.end(d, _none);
      // Once a clear: b and d came back empty again, and are left alone.
      expect(search.asked, hasLength(3));
      expect(search.states, {'site.test': HostCheckState.cleared});
      expect(search.checks.rows.single.searchingAgain, isFalse);
    });

    test('a clear older than the query has its row and asks nobody again; one '
        'that comes after the submit does', () async {
      // The site cleared for an earlier search. This one's requests came
      // after that clear, met its check all the same, and ended on it.
      final search = _Search([a, b])
        ..end(a, _none)
        ..end(b, _failed);
      search.host.addAll([
        hostCheckOf(
          'site.test',
          [a],
          state: HostCheckState.cleared,
          nameless: true,
        ).standing(since: _before),
      ]);
      search.checks.follow();
      expect(search.states, {'site.test': HostCheckState.cleared});
      expect(search.asked, isEmpty);
      await search.meet([
        hostCheckOf(
          'site.test',
          [a],
          state: HostCheckState.checking,
          nameless: true,
        ),
      ]);
      expect(search.asked, isEmpty);
      await search.clear('site.test', at: 2);
      expect(search.asked, [a.id, b.id]);
    });

    test('a section that ends only after the clear is asked again as well, '
        'once', () async {
      final search = _Search([a, b])..checks.follow();
      await search.meet([
        hostCheckOf('site.test', [a, b]),
      ]);
      await search.clear('site.test', at: 2);
      expect(search.asked, isEmpty);
      // Its first request may still run.
      expect(search.checks.rows.single.searchingAgain, isTrue);
      search
        ..end(a, _none)
        ..end(b, _results);
      expect(search.asked, [a.id]);
      search.end(a, _none);
      expect(search.asked, [a.id]);
    });

    test('by itself a section is asked again twice; the third clear asks '
        'nobody', () async {
      final search = _Search([a, b])
        ..end(a, _none)
        ..checks.follow();
      await search.meet([
        hostCheckOf('site.test', [a, b]),
      ]);
      for (var clear = 1; clear <= 3; clear++) {
        await search.clear('site.test', at: 2 * clear);
        search.end(a, _none);
      }
      expect(search.asked, [a.id, a.id]);
      expect(search.states, {'site.test': HostCheckState.cleared});
      expect(search.checks.rows.single.searchingAgain, isTrue, reason: 'b');
      // Another section of its has its own two.
      search.end(b, _failed);
      expect(search.asked, [a.id, a.id, b.id]);
    });

    test("a person's Verify counts anew: its clear asks a section again that "
        'had its two, and two more after it', () async {
      final search = _Search([a])
        ..end(a, _none)
        ..checks.follow();
      await search.meet([
        hostCheckOf('site.test', [a]),
      ]);
      Future<void> again(int at) async {
        await search.clear('site.test', at: at);
        search.end(a, _none);
      }

      await again(1);
      await again(2);
      await again(3);
      expect(search.asked, hasLength(2));

      // It needs a person now, and the clear is heard before the answer.
      await search.meet([
        hostCheckOf('site.test', [a], minutes: 4),
      ]);
      final verified = search.checks.verify('site.test');
      await search.clear('site.test', at: 5);
      expect(search.asked, hasLength(3));
      search
        ..end(a, _none)
        ..host.answer('site.test', cleared: true);
      expect(await verified, isTrue);
      expect(search.asked, hasLength(3), reason: 'once a clear');
      await again(6);
      await again(7);
      await again(8);
      expect(search.asked, hasLength(5));
    });

    test('an answer heard before the clear asks again just as well, and even '
        'while the page is away', () async {
      final search = _Search([a])
        ..end(a, _failed)
        ..checks.follow();
      await search.meet([
        hostCheckOf('site.test', [a]),
      ]);
      final verified = search.checks.verify('site.test');
      search.checks.leave();
      search.host
        ..put(
          hostCheckOf(
            'site.test',
            [a],
            state: HostCheckState.cleared,
            minutes: 2,
          ),
        )
        ..answer('site.test', cleared: true);
      expect(await verified, isTrue);
      expect(search.asked, [a.id]);
      search
        ..end(a, _failed)
        ..checks.follow();
      expect(search.asked, [a.id], reason: 'the same clear');
    });

    test('two hosts cleared ask a section that met both once', () async {
      final search = _Search([a])
        ..end(a, _none)
        ..checks.follow();
      await search.meet([
        for (final host in ['1.test', '2.test'])
          hostCheckOf(host, [a], state: HostCheckState.cleared, minutes: 2),
      ]);
      expect(search.asked, [a.id]);
      search.end(a, _none);
      expect(search.asked, [a.id]);
    });

    test('a check CloudStream has no name for asks every CloudStream section '
        'again, and no other', () async {
      final search = _Search([a, b, d])
        ..end(a, _none)
        ..end(b, _none)
        ..end(d, _failed)
        ..checks.follow();
      await search.meet([hostCheckOf('site.test', const [], nameless: true)]);
      expect(search.asked, isEmpty);
      await search.clear('site.test', at: 2);
      expect(search.asked, [b.id, d.id]);
      expect(search.checks.rows.single.sectionIds, isEmpty);
      expect(search.checks.rows.single.searchingAgain, isTrue);
    });

    test('a section its search refuses to run is asked for the same clear '
        'later', () async {
      final search = _Search([a])
        ..end(a, _none)
        ..checks.follow()
        ..refuses = true;
      await search.meet([
        hostCheckOf('site.test', [a]),
      ]);
      await search.clear('site.test', at: 2);
      expect(search.asked, isEmpty);
      search
        ..refuses = false
        ..checks.sectionsChanged();
      expect(search.asked, [a.id]);
    });
  });

  group('Verify', () {
    test("a site's check is opening from the press on; a second press joins "
        'it; not cleared, its row is as before', () async {
      final search = _Search([a])..checks.follow();
      await search.meet([
        hostCheckOf('site.test', [a]),
      ]);
      search.told = 0;
      final first = search.checks.verify('site.test');
      expect(search.states, {'site.test': HostCheckState.opening});
      expect(search.told, 1);
      final second = search.checks.verify('site.test');
      search.host.answer('site.test', cleared: false);
      expect(await first, isFalse);
      expect(await second, isFalse);
      expect(search.host.verifyCalls, ['site.test']);
      expect(search.states, {'site.test': HostCheckState.needsPerson});
      expect(search.asked, isEmpty);
    });

    test('a host with no row, or one that cleared, is asked nothing', () async {
      final search = _Search([a])..checks.follow();
      await search.meet([
        hostCheckOf('site.test', [a], state: HostCheckState.cleared),
      ]);
      expect(await search.checks.verify('site.test'), isFalse);
      expect(await search.checks.verify('other.test'), isFalse);
      expect(search.host.verifyCalls, isEmpty);
    });

    test('its page is wanted while the person is on the page that asked, and '
        'through the next query there', () async {
      final first = _Search([a])..checks.follow();
      await first.meet([
        hostCheckOf('site.test', [a]),
      ]);
      first.checks.verify('site.test').ignore();
      final isWanted = first.host.verifyWanted['site.test']!;
      expect(isWanted(), isTrue);
      first.checks.leave();
      expect(isWanted(), isFalse, reason: 'left, or covered');
      first.checks.follow();
      expect(isWanted(), isTrue, reason: 'and back before it came');

      first.checks.end();
      expect(isWanted(), isFalse, reason: 'nothing is searched any more');
      final next = _Search([a], after: first);
      expect(isWanted(), isFalse, reason: 'searched while covered');
      next.checks.follow();
      expect(isWanted(), isTrue);
      next.host.answer('site.test', cleared: false);
    });

    test('all in turn: a page the person closes moves on to the next, and one '
        'that cleared by its turn is left out', () async {
      final search = _Search([a])..checks.follow();
      await search.meet([
        for (final host in ['1.test', '2.test', '3.test', '4.test'])
          hostCheckOf(host, [a]),
        hostCheckOf('5.test', [a], state: HostCheckState.checking),
      ]);
      var done = false;
      final all = search.checks
          .verifyAll(stands: _stands)
          .then((_) => done = true);
      await pumpEventQueue();
      expect(search.host.verifyCalls, ['1.test']);
      expect(search.states['2.test'], HostCheckState.needsPerson);
      search.host.answer('1.test', cleared: false);
      await pumpEventQueue();
      expect(search.host.verifyCalls, ['1.test', '2.test']);
      search.host
        ..put(hostCheckOf('3.test', [a], state: HostCheckState.cleared))
        ..answer('2.test', cleared: true);
      await pumpEventQueue();
      expect(search.host.verifyCalls, ['1.test', '2.test', '4.test']);
      expect(done, isFalse);
      search.host.answer('4.test', cleared: false);
      await all;
      expect(done, isTrue);
      // 5 is tried by itself: it never needed the person.
      expect(search.host.verifyCalls, hasLength(3));
    });

    test('one that blocks is shown when it is asked for itself, and never '
        'among all', () async {
      final search = _Search([a])..checks.follow();
      await search.meet([
        hostCheckOf('blocks.test', [a], state: HostCheckState.blocked),
        hostCheckOf('wants.test', [a]),
      ]);
      final all = search.checks.verifyAll(stands: _stands);
      search.host.answer('wants.test', cleared: false);
      await all;
      expect(search.host.verifyCalls, ['wants.test']);

      final own = search.checks.verify('blocks.test');
      expect(search.states['blocks.test'], HostCheckState.opening);
      search.host.answer('blocks.test', cleared: false);
      expect(await own, isFalse);
      expect(search.host.verifyCalls, ['wants.test', 'blocks.test']);
      expect(search.states['blocks.test'], HostCheckState.blocked);
    });

    // The review of 3I-6: somebody may leave the page while a site's own page
    // still loads, and the next one's would open over whatever they went to.
    test('all in turn, until the page that asked no longer stands: asked '
        'before each site but the first', () async {
      final search = _Search([a])..checks.follow();
      await search.meet([
        for (final host in ['1.test', '2.test', '3.test'])
          hostCheckOf(host, [a]),
      ]);
      var stands = true;
      final read = <int>[];
      final all = search.checks.verifyAll(
        stands: () async {
          read.add(search.host.verifyCalls.length);
          return stands;
        },
      );
      expect(search.host.verifyCalls, ['1.test']);
      expect(read, isEmpty);
      search.host.answer('1.test', cleared: false);
      await pumpEventQueue();
      expect(search.host.verifyCalls, ['1.test', '2.test']);
      expect(read, [1]);

      // Left while the second's page shows.
      stands = false;
      search.host.answer('2.test', cleared: false);
      await all;
      expect(search.host.verifyCalls, ['1.test', '2.test']);
      expect(read, [1, 2]);
      expect(search.states.values, everyElement(HostCheckState.needsPerson));
    });

    test('all in turn, in the order they are shown', () async {
      final search = _Search([a])..checks.follow();
      await search.meet([
        hostCheckOf('1.test', [a], state: HostCheckState.checking),
        hostCheckOf('2.test', [a]),
      ]);
      search.checks.open = true;
      await search.meet([
        hostCheckOf('1.test', [a]),
      ]);
      final all = search.checks.verifyAll(stands: _stands);
      search.host.answer('2.test', cleared: false);
      await pumpEventQueue();
      expect(search.host.verifyCalls, ['2.test', '1.test']);
      search.host.answer('1.test', cleared: false);
      await all;
    });

    test("a check that can't be shown didn't clear, and all in turn goes on "
        'past it', () async {
      final search = _Search([a])..checks.follow();
      await search.meet([
        hostCheckOf('1.test', [a]),
        hostCheckOf('2.test', [a]),
      ]);
      search.host.verifyThrows = StateError('no page');
      await search.checks.verifyAll(stands: _stands);
      expect(search.host.verifyCalls, ['1.test', '2.test']);
      expect(search.states.values, everyElement(HostCheckState.needsPerson));
    });

    test("one that runs outlives its query: the next one's row says so, a "
        'press there joins it, and its answer asks there', () async {
      final first = _Search([a])..checks.follow();
      await first.meet([
        hostCheckOf('site.test', [a]),
      ]);
      final pressed = first.checks.verify('site.test');
      first.checks.end();
      first.told = 0;

      final next = _Search([a], after: first)
        ..end(a, _none)
        ..checks.follow();
      expect(next.states, {'site.test': HostCheckState.opening});
      final joined = next.checks.verify('site.test');
      expect(next.host.verifyCalls, ['site.test']);
      next.host
        ..put(
          hostCheckOf(
            'site.test',
            [a],
            state: HostCheckState.cleared,
            minutes: 2,
          ),
        )
        ..answer('site.test', cleared: true);
      expect(await pressed, isTrue);
      expect(await joined, isTrue);
      expect(next.asked, [a.id]);
      expect(next.states, {'site.test': HostCheckState.cleared});
      expect(first.told, 0);
      expect(first.asked, isEmpty);
    });
  });

  test("a silenced host's word is taken back, and its row hears of it at "
      'once', () async {
    final search = _Search([a])..checks.follow();
    await search.meet([
      hostCheckOf(
        'site.test',
        [a],
        silenced: true,
        state: HostCheckState.unreachable,
      ),
    ]);
    expect(search.checks.rows.single.silenced, isTrue);
    search.told = 0;
    search.checks.unsilence('site.test');
    expect(search.host.unsilenceCalls, ['site.test']);
    expect(
      search.checks.rows.single,
      SearchCheck(
        host: 'site.test',
        state: HostCheckState.unreachable,
        sectionIds: {a.id},
      ),
    );
    expect(search.told, 1);
  });

  test('two rows are equal by every field', () {
    const row = SearchCheck(host: 'a.test', state: HostCheckState.checking);
    expect(row, SearchCheck(host: 'a.test', state: row.state));
    for (final other in const [
      SearchCheck(host: 'b.test', state: HostCheckState.checking),
      SearchCheck(host: 'a.test', state: HostCheckState.opening),
      SearchCheck(
        host: 'a.test',
        state: HostCheckState.checking,
        elsewhere: 'c.test',
      ),
      SearchCheck(
        host: 'a.test',
        state: HostCheckState.checking,
        movedFrom: 'c.test',
      ),
      SearchCheck(
        host: 'a.test',
        state: HostCheckState.checking,
        silenced: true,
      ),
      SearchCheck(
        host: 'a.test',
        state: HostCheckState.checking,
        sectionIds: {'s'},
      ),
      SearchCheck(
        host: 'a.test',
        state: HostCheckState.checking,
        nameless: true,
      ),
      SearchCheck(
        host: 'a.test',
        state: HostCheckState.checking,
        searchingAgain: true,
      ),
    ]) {
      expect(row == other, isFalse, reason: '$other');
    }
  });
}

/// When a check stood already: half an hour before the submit.
final _before = checkQueryAt.subtract(const Duration(minutes: 30));

/// A page that stands until the end.
Future<bool> _stands() async => true;

const _searching = SearchSectionStatus.searching;
const _results = SearchSectionStatus.results;
const _none = SearchSectionStatus.none;
const _failed = SearchSectionStatus.failed;
const _cutShort = SearchSectionStatus.cutShort;

String _sourceOf(SearchableProvider entry) =>
    checkSourceOfProvider(entry.plugin, entry.provider);

/// [entry]'s section at [status], with one title when it has results.
SearchSection _section(
  SearchableProvider entry,
  SearchSectionStatus status, {
  FailureReason? failure,
}) => SearchSection(
  provider: entry,
  status: status,
  failure: failure ?? (status == _failed ? FailureReason.other : null),
  hits: status == _results
      ? const [
          SearchHit(
            title: 'Dune',
            target: TmdbTitle(TmdbKind.movie, 1, name: 'Dune'),
          ),
        ]
      : const [],
);

/// One query's checks over sections the case holds, each asked and searching
/// to begin with; [host] is the app's host checks.
final class _Search {
  _Search(List<SearchableProvider> entries, {_Search? after})
    : host = after?.host ?? FakeSearchHostChecks(),
      sections = [for (final entry in entries) _section(entry, _searching)] {
    checks = SearchChecks(
      checks: host,
      since: checkQueryAt,
      sections: () => sections,
      askAgain: _askAgain,
      onChange: () => told++,
      after: after?.checks,
    );
    addTearDown(checks.end);
  }

  final FakeSearchHostChecks host;
  final List<SearchSection> sections;
  late final SearchChecks checks;

  /// How often it told of a change.
  int told = 0;

  /// Each section asked again, in order.
  final asked = <String>[];

  /// Whether the search runs none again, as for a provider that has gone.
  bool refuses = false;

  List<String> get hosts => [for (final row in checks.rows) row.host];

  Map<String, HostCheckState> get states => {
    for (final row in checks.rows) row.host: row.state,
  };

  /// [entry]'s section ends as [status], told as a fan-out tells it.
  void end(
    SearchableProvider entry,
    SearchSectionStatus status, {
    FailureReason? failure,
  }) {
    _put(entry.id, status, failure: failure);
    checks.sectionsChanged();
  }

  /// Each of [checks] in its host's place, and heard.
  Future<void> meet(List<HostCheck> checks) async {
    checks.forEach(host.put);
    host.emit();
    await pumpEventQueue();
  }

  /// [hostName]'s check, as the fake holds it, cleared [at] minutes after the
  /// submit, and heard.
  Future<void> clear(String hostName, {required int at}) {
    final met = host
        .since(checkQueryAt)
        .singleWhere((check) => check.host == hostName);
    final when = checkQueryAt.add(Duration(minutes: at));
    return meet([
      met.standing(state: HostCheckState.cleared, since: when, metAt: when),
    ]);
  }

  bool _askAgain(String sectionId) {
    if (refuses) return false;
    asked.add(sectionId);
    _put(sectionId, _searching);
    checks.sectionsChanged();
    return true;
  }

  void _put(
    String sectionId,
    SearchSectionStatus status, {
    FailureReason? failure,
  }) {
    final at = sections.indexWhere((kept) => kept.provider.id == sectionId);
    sections[at] = _section(sections[at].provider, status, failure: failure);
  }
}
