// Plan 3D (Task 3D-5; Ruling 3D-13, with I6, M10 and N7; R3-9, R3-72): host
// checks, the seam Home, Search and the title page read the app's bot checks
// through, over the clearance (`clearance.dart`) in types of their own: each
// check's host, its state, its two times, the host it was sent to and its
// sources' labels, never an address; a check filed under `cs3` counting for
// every CloudStream source; Verify through the solver, a person waiting. And
// where a provider's calls file their checks (`checkSourceOfProvider`), and
// 2E's carried helper that reads a source back to its extension
// (`extensionOfCheckSource`), its meaning kept.
//
// The clearance is set up as the app's, through `Clearance.instance.debugUse`
// as app_clearance_access_test.dart sets it up: a ClearanceStore in a
// temporary file, the Public Suffix List's SiteKeys, and a ClearanceSolver
// whose checks run on a clock the test sets and whose pages are fakes. The
// test imports the legacy clearance files to set it up; host_checks.dart
// imports clearance.dart alone. The case before the clearance is ready runs
// over a clearance of its own that is never ready, so it holds in any order
// (M10).
//
// Every site, add-on, plugin and address is made up.
library;

import 'dart:async';
import 'dart:io';

import 'package:challenge_browser/challenge_browser.dart'
    show ChallengeSheetResult;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:sky_extensions/sky_extensions.dart'
    show SkyStreamRegistered, SkyStreamRuntime, SkyStreamServed, StremioAddon;
import 'package:skystream/common/extensions/host_checks.dart';
import 'package:skystream/core/network/clearance/clearance.dart';
import 'package:skystream/core/network/clearance/clearance_solver.dart';
import 'package:skystream/core/network/clearance/clearance_store.dart';
import 'package:skystream/core/network/clearance/site_checks.dart';
import 'package:skystream/core/network/clearance/site_keys.dart';

import '../../core/network/clearance/fakes.dart';
import '../home/support/home_fakes.dart';

/// The Public Suffix List, which the clearance reads site names with.
final _keys = SiteKeys.parse(
  File('assets/clearance/public_suffix_list.dat').readAsStringSync(),
);

/// The times the checks are met at, in order: [_t0] before every check, and
/// [_t4] after them all.
final _t0 = DateTime(2026, 11, 27, 9);
final _t1 = DateTime(2026, 11, 27, 9, 1);
final _t2 = DateTime(2026, 11, 27, 9, 2);
final _t3 = DateTime(2026, 11, 27, 9, 3);
final _t4 = DateTime(2026, 11, 27, 9, 4);

/// A CloudStream provider's source, whose plugin met no check of its own.
const _cloudStream = 'cs3:a1b2c3d4e5/P/N';

/// The five forms a check's source is kept in (Ruling 3D-13; I6, N7): a
/// SkyStream namespace's, a CloudStream provider's id, CloudStream's when its
/// engine can't say which provider, a Nuvio scraper's key, and a Stremio
/// add-on's host.
final _labelForms = [
  RegExp(r'^js:[A-Za-z0-9_]+$'),
  RegExp(r'^cs3:[^/]+/[^/]+/.+$'),
  RegExp(r'^cs3$'),
  RegExp(r'^nuvio:[^/]+/.+$'),
  RegExp(r'^stremio:[^/\s]+$'),
];

/// The check a request of [source] met at [host] at [at], and nothing since:
/// being checked.
HostCheck _checking(String host, String source, DateTime at) => HostCheck(
  host: host,
  state: HostCheckState.checking,
  since: at,
  metAt: at,
  sources: {source},
);

/// A check that clears while it shows: the check, then the site with a fresh
/// clearance.
List<Step> _clears() => [
  const Step.check(),
  const Step.check(),
  const Step('Example', clearance: 'made-up'),
];

void main() {
  late Directory folder;
  late ClearanceStore store;
  late ClearanceSolver solver;
  late SiteChecks checks;

  /// What the checks' clock reads.
  late DateTime now;

  setUp(() {
    folder = Directory.systemTemp.createTempSync('task_3d5_host_checks_');
    store = ClearanceStore(
      file: File(p.join(folder.path, 'clearance', 'clearances.json')),
    );
    now = _t1;
    checks = SiteChecks(clock: () => now);
    solver = ClearanceSolver(
      store: store,
      siteKeys: _keys,
      checks: checks,
      openPage: PageFactory([
        FakePage(_clears()),
        FakePage(const [Step.check()]),
      ]).call,
      pollEvery: const Duration(milliseconds: 2),
      needsPersonAfter: const Duration(milliseconds: 150),
      giveUpAfter: const Duration(milliseconds: 400),
      idlePages: const Duration(milliseconds: 300),
      callLimit: const Duration(milliseconds: 100),
    );
    Clearance.instance.debugUse(
      store: store,
      siteKeys: _keys,
      solver: solver,
      checks: checks,
    );
  });

  tearDown(() async {
    await store.flush();
    folder.deleteSync(recursive: true);
  });

  /// [site]'s check met by a request of [source] at [at].
  void meet(String site, String source, {required DateTime at}) {
    now = at;
    checks.met(site, source: source);
  }

  test('every CheckState has its HostCheckState', () {
    for (final (i, state) in CheckState.values.indexed) {
      checks.update('s$i.test', state);
    }
    final read = const AppHostChecks().since(_t0);
    expect(
      [for (final check in read) check.state],
      [
        for (final state in CheckState.values)
          state == CheckState.needsYou
              ? HostCheckState.needsPerson
              : HostCheckState.values.byName(state.name),
      ],
    );
    expect({
      for (final check in read) check.state,
    }, HostCheckState.values.toSet());
    expect(HostCheckState.values, hasLength(CheckState.values.length));
    // A person can clear it, or it is under way, as the clearance's own
    // check says.
    for (final (i, check) in read.indexed) {
      final own = checks['s$i.test']!;
      expect(check.wantsPerson, own.wantsPerson, reason: '${own.state}');
      expect(check.pending, own.pending, reason: '${own.state}');
    }
  });

  test('a browser too old for the check can be updated where a store has it, '
      'and no other check says so', () {
    checks
      ..update('old.test', CheckState.outdated)
      ..update('gone.test', CheckState.unreachable);
    Map<String, bool> read() => {
      for (final check in const AppHostChecks().since(_t0))
        check.host: check.canUpdate,
    };
    expect(read(), {'old.test': false, 'gone.test': false});
    solver.engineUpdatable = true;
    expect(read(), {'old.test': true, 'gone.test': false});
  });

  test('latestFor finds the newest check a source met since a time, a cs3 '
      'check counting for every CloudStream source', () {
    meet('one.test', 'js:alpha', at: _t1);
    meet('two.test', 'cs3', at: _t2);
    meet('three.test', 'js:alpha', at: _t3);
    const hostChecks = AppHostChecks();
    expect(
      hostChecks.latestFor('js:alpha', since: _t0),
      _checking('three.test', 'js:alpha', _t3),
    );
    expect(
      hostChecks.latestFor(_cloudStream, since: _t0),
      _checking('two.test', 'cs3', _t2),
    );
    expect(
      hostChecks.latestFor('js:alpha', since: _t3),
      _checking('three.test', 'js:alpha', _t3),
      reason: 'a check met at the time counts',
    );
    expect(hostChecks.latestFor('js:alpha', since: _t4), isNull);
    expect(hostChecks.latestFor(_cloudStream, since: _t4), isNull);
  });

  test('since finds the checks met since a time, by source, a cs3 check '
      'counting for every CloudStream source', () {
    meet('one.test', 'js:alpha', at: _t1);
    meet('two.test', 'cs3', at: _t2);
    meet('three.test', 'js:alpha', at: _t3);
    const hostChecks = AppHostChecks();
    final one = _checking('one.test', 'js:alpha', _t1);
    final two = _checking('two.test', 'cs3', _t2);
    final three = _checking('three.test', 'js:alpha', _t3);
    expect(hostChecks.since(_t0, sources: {_cloudStream}), [two]);
    expect(hostChecks.since(_t0, sources: {'js:alpha'}), [one, three]);
    expect(hostChecks.since(_t0), [one, two, three]);
  });

  test('a host met again since a time is found in the state it stands in: one '
      'that waits for the person, or was found to block, in a new search right '
      'after the first', () {
    // Plan 3I, Task 3I-6: the new search's request meets the check and fails
    // at once, with nothing of the check changed but when it was last met
    // (clearance_interceptor.dart). Its row must show again.
    const hostChecks = AppHostChecks();
    const states = {
      'one.test': (CheckState.needsYou, HostCheckState.needsPerson),
      'two.test': (CheckState.blocked, HostCheckState.blocked),
      'three.test': (CheckState.ineffective, HostCheckState.ineffective),
    };
    for (final MapEntry(key: host, value: (state, _)) in states.entries) {
      meet(host, 'js:alpha', at: _t1);
      now = _t2;
      checks.update(host, state);
    }
    expect(hostChecks.since(_t3), isEmpty, reason: 'met before the search');

    for (final host in states.keys) {
      meet(host, 'js:alpha', at: _t4);
    }
    expect(hostChecks.since(_t3, sources: {'js:alpha'}), [
      for (final MapEntry(key: host, value: (_, state)) in states.entries)
        HostCheck(
          host: host,
          state: state,
          since: _t2,
          metAt: _t4,
          sources: const {'js:alpha'},
        ),
    ]);
  });

  test('a check is met by each source it names, and one filed under cs3 by '
      "every CloudStream provider's source too: the rule since reads the "
      "clearance's checks by (3G-6b's review, m-6)", () {
    final own = _checking('one.test', 'js:alpha', _t1);
    expect(own.metBy('js:alpha'), isTrue);
    expect(own.metBy('js:beta'), isFalse);
    expect(own.metBy(_cloudStream), isFalse, reason: 'not filed under cs3');

    final wide = _checking('two.test', 'cs3', _t2);
    expect(wide.metBy('cs3'), isTrue, reason: 'its own source');
    expect(wide.metBy(_cloudStream), isTrue, reason: "a provider's source");
    expect(wide.metBy('js:alpha'), isFalse, reason: 'no CloudStream source');
    expect(wide.metBy('js:cs3'), isFalse, reason: 'a namespace named cs3');

    final provider = _checking('three.test', _cloudStream, _t3);
    expect(provider.metBy(_cloudStream), isTrue);
    expect(provider.metBy('cs3:a1b2c3d4e5/P/M'), isFalse, reason: 'another');
    expect(provider.metBy('cs3'), isFalse, reason: 'cs3 names no provider');

    // AppHostChecks' since agrees, source by source, over the clearance.
    meet('one.test', 'js:alpha', at: _t1);
    meet('two.test', 'cs3', at: _t2);
    meet('three.test', _cloudStream, at: _t3);
    const hostChecks = AppHostChecks();
    final all = hostChecks.since(_t0);
    expect(all, hasLength(3));
    for (final source in [
      'js:alpha',
      'js:beta',
      'cs3',
      _cloudStream,
      'cs3:a1b2c3d4e5/P/M',
    ]) {
      expect(hostChecks.since(_t0, sources: {source}), [
        for (final check in all)
          if (check.metBy(source)) check,
      ], reason: source);
    }
  });

  test('a check names its host, and the host it was sent to, never an '
      'address', () {
    // The store keeps the address a check was met at, which can hold a key.
    store.recordCheck('site.test', 'https://a.site.test/watch/7?api_key=k');
    checks
      ..met('site.test', source: 'js:alpha')
      ..update('site.test', CheckState.sentElsewhere, elsewhere: 'away.test');
    const hostChecks = AppHostChecks();
    final check = hostChecks.latestFor('js:alpha', since: _t0)!;
    expect(check.host, 'site.test');
    expect(check.elsewhere, 'away.test');
    expect(check.state, HostCheckState.sentElsewhere);
    expect(hostChecks.since(_t0), [check]);
    for (final text in [
      check.host,
      check.elsewhere!,
      ...check.sources,
      '$check',
    ]) {
      expect(text, isNot(contains('://')));
      expect(text, isNot(contains('watch')));
      expect(text, isNot(contains('api_key')));
    }

    // Its toString cuts any address it is given to its host.
    final given = HostCheck(
      host: 'https://a.site.test/watch/7?api_key=k',
      state: HostCheckState.sentElsewhere,
      since: _t1,
      metAt: _t1,
      elsewhere: 'https://away.test/landing/2?token=t',
      sources: const {'nuvio:0123456789ab/https://evil.test/path?key=v'},
    );
    final text = '$given';
    expect(text, contains('a.site.test'));
    expect(text, contains('away.test'));
    expect(text, contains('evil.test'));
    for (final part in [
      'watch',
      'api_key',
      'landing',
      'token',
      'path',
      'key=v',
    ]) {
      expect(text, isNot(contains(part)));
    }
  });

  test("a check's sources are labels of five forms, never an address", () {
    for (final source in [
      'js:alpha',
      _cloudStream,
      'cs3',
      'nuvio:0123456789ab/local',
      'stremio:addon.test',
      // A catalog fetch's repository, and a Nuvio repository's: no
      // extension's.
      'skystream:repo.test',
      'nuvio:repo.test',
    ]) {
      checks.met('site.test', source: source);
    }
    // Sources holding an address, each in a form a label takes but for it:
    // with `://`; with its JSON-escaped form `:\/\/`, which sky_core reads as
    // an address too; and with a bare escaped `\/\/`.
    for (final source in [
      'cs3:a1b2c3d4e5/P/https://evil.test/k?key=v',
      'nuvio:0123456789ab/https://evil.test/k',
      'stremio:https://addon.test/manifest.json',
      'js:https://evil.test/k',
      'https://evil.test/k',
      r'cs3:a1b2c3d4e5/P/https:\/\/evil.test\/k',
      r'nuvio:0123456789ab/https:\/\/evil.test\/k',
      r'nuvio:0123456789ab/\/\/evil.test\/k',
      r'stremio:https:\/\/addon.test\/manifest.json',
      r'js:https:\/\/evil.test\/k',
    ]) {
      checks.met('other.test', source: source);
    }
    // Sources with no address at all, each failing its own form's rule: a
    // namespace holds only letters, digits and `_`; a CloudStream provider's
    // id names its provider; an add-on's label is a host alone, with no
    // path, query, fragment, sign-in or space.
    for (final source in [
      'js:alpha/k?key=v',
      'cs3:a1b2c3d4e5/P',
      'stremio:addon.test/k/manifest.json',
      'stremio:user:k@addon.test',
      'stremio:addon.test?key=v',
      'stremio:addon.test#k',
      r'stremio:addon.test\k',
      'stremio:addon test',
    ]) {
      checks.met('other.test', source: source);
    }
    final [site, other] = const AppHostChecks().since(_t0);
    expect(site.host, 'site.test');
    expect(site.sources, {
      'js:alpha',
      _cloudStream,
      'cs3',
      'nuvio:0123456789ab/local',
      'stremio:addon.test',
    });
    for (final source in site.sources) {
      expect(source, isNot(contains('://')));
      expect(
        _labelForms.where((form) => form.hasMatch(source)),
        hasLength(1),
        reason: source,
      );
    }
    expect(other.host, 'other.test');
    expect(other.sources, isEmpty);
  });

  // Plan 3I, Task 3I-6: what a row of the site checks' box says of a host.
  test('a check names the providers whose own source met it; one filed under '
      'cs3 is a CloudStream extension nobody could name', () {
    meet('one.test', 'js:alpha', at: _t1);
    meet('two.test', 'cs3', at: _t2);
    meet('three.test', _cloudStream, at: _t3);
    checks.met('three.test', source: 'cs3');
    final [one, two, three] = const AppHostChecks().since(_t0);

    expect(one.names('js:alpha'), isTrue);
    expect(one.names('js:beta'), isFalse);
    expect(one.nameless, isFalse);

    expect(two.names(_cloudStream), isFalse, reason: 'met by no name');
    expect(two.names('cs3'), isFalse, reason: 'cs3 is no name');
    expect(two.nameless, isTrue);
    expect(two.metBy(_cloudStream), isTrue, reason: 'it may have been this');

    expect(three.names(_cloudStream), isTrue);
    expect(three.names('cs3:a1b2c3d4e5/P/M'), isFalse);
    expect(three.nameless, isTrue, reason: 'and one nobody could name');
  });

  test('a check says which site its host moved from, never as an '
      'address', () {
    checks.met('site.test', source: 'js:alpha', movedFrom: 'old.test');
    meet('other.test', 'js:alpha', at: _t2);
    final [moved, other] = const AppHostChecks().since(_t0);
    expect(moved.movedFrom, 'old.test');
    expect(other.movedFrom, isNull);

    HostCheck from(String? movedFrom) => HostCheck(
      host: 'site.test',
      state: HostCheckState.checking,
      since: _t1,
      metAt: _t1,
      movedFrom: movedFrom,
    );
    expect(from('old.test'), from('old.test'));
    expect(from('old.test').hashCode, from('old.test').hashCode);
    expect(from('old.test'), isNot(from(null)));
    final text = '${from('https://old.test/watch/7')}';
    expect(text, contains('old.test'));
    expect(text, isNot(contains('watch')));
  });

  test("a host the person silenced says so, and unsilence takes that back "
      'for good, firing no change', () async {
    meet('site.test', 'js:alpha', at: _t1);
    meet('other.test', 'js:alpha', at: _t2);
    store.setQuiet('site.test', true);
    const hostChecks = AppHostChecks();
    List<(String, bool)> read() => [
      for (final check in hostChecks.since(_t0)) (check.host, check.silenced),
    ];
    expect(read(), [('site.test', true), ('other.test', false)]);
    expect(
      hostChecks.latestFor('js:alpha', since: _t0)!.silenced,
      isFalse,
      reason: "the newest, other.test's",
    );

    await pumpEventQueue();
    var fired = 0;
    final listening = hostChecks.changes.listen((_) => fired++);
    addTearDown(listening.cancel);
    hostChecks.unsilence('site.test');
    expect(store.isQuiet('site.test'), isFalse, reason: 'saved');
    expect(read(), [('site.test', false), ('other.test', false)]);
    // One the person never silenced: nothing to take back.
    hostChecks.unsilence('other.test');
    await pumpEventQueue();
    expect(fired, 0, reason: 'whoever calls it reads the checks again');

    HostCheck check({required bool silenced}) => HostCheck(
      host: 'site.test',
      state: HostCheckState.needsPerson,
      since: _t1,
      metAt: _t1,
      silenced: silenced,
    );
    expect(check(silenced: true), check(silenced: true));
    expect(check(silenced: true), isNot(check(silenced: false)));
    expect('${check(silenced: true)}', contains('silenced'));
    expect('${check(silenced: false)}', isNot(contains('silenced')));
  });

  test('verify asks the solver for a person and answers whether the host '
      'cleared', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    expect(hostChecksProvider.isAutoDispose, isFalse);
    final hostChecks = container.read(hostChecksProvider);
    expect(hostChecks, isA<AppHostChecks>());

    final shown = <String>[];
    // The person stays until the check clears.
    solver.presenter =
        ({required page, required site, required cleared}) async {
          shown.add(site);
          await cleared;
          return ChallengeSheetResult.verified;
        };
    expect(await hostChecks.verify('example.com'), isTrue);
    expect(shown, ['example.com']);

    // The person leaves the check as it stands.
    solver.presenter =
        ({required page, required site, required cleared}) async {
          shown.add(site);
          return ChallengeSheetResult.closed;
        };
    expect(await hostChecks.verify('other.test'), isFalse);
    expect(shown, ['example.com', 'other.test']);
    expect(
      [for (final check in hostChecks.since(_t0)) check.state],
      [HostCheckState.cleared, HostCheckState.needsPerson],
    );

    // A page that was left meanwhile has nobody to show it to.
    expect(
      await hostChecks.verify('other.test', stillWanted: () => false),
      isFalse,
    );
    expect(shown, ['example.com', 'other.test']);

    // A stored failure names the host that answered; the check is its site's.
    expect(await hostChecks.verify('cdn.Other.test'), isFalse);
    expect(shown, ['example.com', 'other.test', 'other.test']);
    expect(hostChecks.since(_t0), hasLength(2));
    store.setQuiet('other.test', true);
    hostChecks.unsilence('cdn.other.test');
    expect(store.isQuiet('other.test'), isFalse);
  });

  test('before the clearance is ready nothing is found and verify asks '
      'nothing', () async {
    // The app's clearance is ready, and holds a check: the one given is read.
    checks.met('site.test', source: 'js:alpha');
    final clearance = _NeverReady();
    final hostChecks = AppHostChecks(clearance: clearance);
    var fired = 0;
    final listening = hostChecks.changes.listen((_) => fired++);
    addTearDown(listening.cancel);
    // While its init runs, then after one that left it unready.
    for (final ended in [false, true]) {
      if (ended) clearance.endInit();
      await pumpEventQueue();
      expect(hostChecks.latestFor('js:alpha', since: _t0), isNull);
      expect(hostChecks.latestFor(_cloudStream, since: _t0), isNull);
      expect(hostChecks.since(_t0), isEmpty);
      expect(hostChecks.since(_t0, sources: {'js:alpha'}), isEmpty);
      expect(await hostChecks.verify('site.test'), isFalse);
      hostChecks.unsilence('site.test');
      checks.update('site.test', CheckState.cleared);
      await pumpEventQueue();
      expect(fired, 0);
      expect(clearance.asked, isEmpty);
    }
  });

  test('changes fires after a check changes', () async {
    var fired = 0;
    final listening = const AppHostChecks().changes.listen((_) => fired++);
    addTearDown(listening.cancel);
    await pumpEventQueue();
    expect(fired, 0);
    checks.met('site.test', source: 'js:alpha');
    await pumpEventQueue();
    expect(fired, 1);
    checks.update('site.test', CheckState.cleared);
    await pumpEventQueue();
    expect(fired, 2);
  });

  test('with the clearance ready, changes reaches its listener at once: a '
      'change queued before the listen, or made right after it, is '
      'heard', () async {
    checks
      ..met('site.test', source: 'js:alpha')
      ..update('site.test', CheckState.needsYou);
    await pumpEventQueue();
    const hostChecks = AppHostChecks();

    // A clear a solve has queued, which lands in the microtask after the
    // listen: the listener hears it, and a read right after the listen sees
    // the check wanting a person, so neither misses the clear.
    scheduleMicrotask(() => checks.update('site.test', CheckState.cleared));
    var fired = 0;
    final listening = hostChecks.changes.listen((_) => fired++);
    addTearDown(listening.cancel);
    expect(
      hostChecks.latestFor('js:alpha', since: _t0)!.state,
      HostCheckState.needsPerson,
    );
    await pumpEventQueue();
    expect(fired, 1);
    expect(
      hostChecks.latestFor('js:alpha', since: _t0)!.state,
      HostCheckState.cleared,
    );

    // A change made right after another listen, in the same turn.
    var heard = 0;
    final again = hostChecks.changes.listen((_) => heard++);
    addTearDown(again.cancel);
    checks.update('site.test', CheckState.needsYou);
    await pumpEventQueue();
    expect(heard, 1);
    expect(fired, 2);
  });

  test("checkSourceOfProvider is where a provider's calls file their "
      'checks', () {
    expect(
      checkSourceOfProvider(alphaBase.plugin, alphaBase.provider),
      'js:dev_skystream_home_alpha',
    );
    expect(
      checkSourceOfProvider(alphaSub.plugin, alphaSub.provider),
      'js:dev_skystream_home_alpha__sub1',
    );
    expect(
      checkSourceOfProvider(homeCs.plugin, homeCs.provider),
      'cs3:a1b2c3d4e5/HomePlugin/Home Provider',
    );
    // A CloudStream plugin with no provider named: CloudStream's own source
    // for a request it can't say is whose. A Nuvio scraper and a Stremio
    // add-on file theirs under their labels.
    expect(checkSourceOfProvider(homeCs.plugin, null), 'cs3');
    expect(
      checkSourceOfProvider(
        const ExtensionId(ExtensionSystem.nuvio, '0123456789ab/local'),
        null,
      ),
      'nuvio:0123456789ab/local',
    );
    expect(
      checkSourceOfProvider(
        const ExtensionId(
          ExtensionSystem.stremio,
          'https://addon.test/key-made-up/manifest.json',
        ),
        null,
      ),
      'stremio:addon.test',
    );
  });

  test("extensionOfCheckSource reads each system's source back to its "
      'extension, and none where a source names no one', () {
    expect(
      extensionOfCheckSource(_cloudStream),
      const ExtensionId(ExtensionSystem.cloudstream, 'a1b2c3d4e5/P'),
    );
    expect(extensionOfCheckSource('cs3'), isNull);
    expect(
      extensionOfCheckSource('nuvio:0123456789ab/local'),
      const ExtensionId(ExtensionSystem.nuvio, '0123456789ab/local'),
    );
    expect(extensionOfCheckSource('nuvio:repo.test'), isNull);

    const alpha = SkyStreamRegistered(
      plugin: ExtensionId(
        ExtensionSystem.skystream,
        'dev.skystream.home.alpha',
      ),
      name: 'Alpha',
      registration: 1,
      providers: [
        SkyStreamServed(
          namespace: 'dev_skystream_home_alpha__sub1',
          name: 'Alpha One',
          subId: 'sub1',
        ),
      ],
    );
    for (final source in [
      'js:dev_skystream_home_alpha',
      'js:dev_skystream_home_alpha__sub1',
    ]) {
      expect(
        extensionOfCheckSource(source, skyStream: [alpha]),
        alpha.plugin,
        reason: source,
      );
      expect(extensionOfCheckSource(source), isNull, reason: source);
    }
    SkyStreamRegistered oneProvider(String packageName) => SkyStreamRegistered(
      plugin: ExtensionId(ExtensionSystem.skystream, packageName),
      name: packageName,
      registration: 1,
      providers: [
        SkyStreamServed(
          namespace: SkyStreamRuntime.baseNamespaceOf(packageName),
          name: packageName,
        ),
      ],
    );
    expect(
      extensionOfCheckSource('js:a_b', skyStream: [alpha, oneProvider('a.b')]),
      const ExtensionId(ExtensionSystem.skystream, 'a.b'),
    );
    expect(
      extensionOfCheckSource(
        'js:a_b',
        skyStream: [oneProvider('a.b'), oneProvider('a_b')],
      ),
      isNull,
      reason: 'a namespace two packages share',
    );

    // A plugin's settings, and a dynamic plugin's bootstrap, which asks for
    // its sub-providers, file their requests under namespaces of their own
    // beside the base's: each reads back to its plugin, a dynamic plugin's
    // before its list is read among them (Ruling 3D-32, amending 3D-13).
    const dynamicPlugin = SkyStreamRegistered(
      plugin: ExtensionId(ExtensionSystem.skystream, 'dev.skystream.home.dyn'),
      name: 'Dynamic',
      registration: 1,
      providers: null,
    );
    for (final (source, plugin) in [
      ('js:dev_skystream_home_alpha__settings', alpha),
      ('js:dev_skystream_home_alpha__bootstrap', alpha),
      ('js:dev_skystream_home_dyn__bootstrap', dynamicPlugin),
      ('js:dev_skystream_home_dyn__settings', dynamicPlugin),
    ]) {
      expect(
        extensionOfCheckSource(source, skyStream: [alpha, dynamicPlugin]),
        plugin.plugin,
        reason: source,
      );
      expect(extensionOfCheckSource(source), isNull, reason: source);
    }
    for (final source in ['js:a_b__settings', 'js:a_b__bootstrap']) {
      expect(
        extensionOfCheckSource(source, skyStream: [alpha, oneProvider('a.b')]),
        const ExtensionId(ExtensionSystem.skystream, 'a.b'),
        reason: source,
      );
      expect(
        extensionOfCheckSource(
          source,
          skyStream: [oneProvider('a.b'), oneProvider('a_b')],
        ),
        isNull,
        reason: '$source: a base two packages share',
      );
    }

    StremioAddon addon(String path) {
      final address = 'https://addon.test/$path/manifest.json';
      return StremioAddon(
        id: ExtensionId(ExtensionSystem.stremio, address),
        manifestUrl: address,
      );
    }

    final one = addon('one');
    expect(
      extensionOfCheckSource('stremio:addon.test', stremio: [one]),
      one.id,
    );
    expect(
      extensionOfCheckSource(
        'stremio:addon.test',
        stremio: [one, addon('two')],
      ),
      isNull,
      reason: 'a host two add-ons share',
    );

    for (final source in [
      'repository:x',
      '',
      r'nuvio:0123456789ab/https:\/\/evil.test\/k',
      r'cs3:a1b2c3d4e5/P/https:\/\/evil.test\/k',
    ]) {
      expect(
        extensionOfCheckSource(source, skyStream: [alpha], stremio: [one]),
        isNull,
        reason: source,
      );
    }
  });

  test('FakeHostChecks answers latestFor and since as AppHostChecks does, '
      'fires its changes at emit, and records each verify and answers it as '
      'the test says', () async {
    meet('one.test', 'js:alpha', at: _t1);
    meet('two.test', 'cs3', at: _t2);
    meet('three.test', 'js:alpha', at: _t3);
    const app = AppHostChecks();
    final fake = FakeHostChecks()..checks.addAll(app.since(_t0));
    for (final at in [_t0, _t2, _t3, _t4]) {
      for (final source in ['js:alpha', _cloudStream, 'cs3', 'js:beta']) {
        expect(
          fake.latestFor(source, since: at),
          app.latestFor(source, since: at),
          reason: '$source since $at',
        );
        expect(
          fake.since(at, sources: {source}),
          app.since(at, sources: {source}),
          reason: '$source since $at',
        );
      }
      expect(fake.since(at), app.since(at), reason: 'since $at');
    }

    var fired = 0;
    final listening = fake.changes.listen((_) => fired++);
    addTearDown(listening.cancel);
    fake.emit();
    await pumpEventQueue();
    expect(fired, 1);

    expect(await fake.verify('one.test'), isFalse);
    fake.verifyAnswer = (host) async => host == 'two.test';
    expect(await fake.verify('two.test'), isTrue);
    expect(fake.verifyCalls, ['one.test', 'two.test']);

    // A silenced host, taken back: as the app's, with no change fired.
    store.setQuiet('one.test', true);
    fake.checks
      ..clear()
      ..addAll(app.since(_t0));
    expect(fake.checks.first.silenced, isTrue);
    app.unsilence('one.test');
    fake.unsilence('one.test');
    expect(fake.since(_t0), app.since(_t0));
    expect(fake.checks.first.silenced, isFalse);
    await pumpEventQueue();
    expect(fired, 1, reason: 'emit alone fires');
  });

  test("FakeHostChecks' changes is AppHostChecks': ready, one read takes "
      'many listeners and reaches them at once; not ready, each read takes '
      'one listener and forwards from readiness on, and nothing is found or '
      'asked', () async {
    // The real ones: over the app's clearance, ready, and over one that is
    // not, whose init never ends.
    final real = const AppHostChecks().changes;
    expect(real.isBroadcast, isTrue);
    final unreadyReal = AppHostChecks(clearance: _NeverReady()).changes;
    expect(unreadyReal.isBroadcast, isFalse);
    final realListening = unreadyReal.listen((_) {});
    addTearDown(realListening.cancel);
    expect(() => unreadyReal.listen((_) {}), throwsStateError);

    // The fake, ready: two listeners on one read, a change right after.
    final ready = FakeHostChecks();
    final read = ready.changes;
    expect(read.isBroadcast, isTrue);
    var heard = 0;
    final first = read.listen((_) => heard++);
    final second = read.listen((_) => heard++);
    addTearDown(first.cancel);
    addTearDown(second.cancel);
    ready.emit();
    await pumpEventQueue();
    expect(heard, 2);

    // The fake, not ready, holding a check all the same.
    meet('one.test', 'js:alpha', at: _t1);
    final met = const AppHostChecks().since(_t0);
    final unready = FakeHostChecks(ready: false)..checks.addAll(met);
    final unreadyRead = unready.changes;
    expect(unreadyRead.isBroadcast, isFalse);
    var fired = 0;
    final listening = unreadyRead.listen((_) => fired++);
    addTearDown(listening.cancel);
    expect(() => unreadyRead.listen((_) {}), throwsStateError);
    expect(unready.latestFor('js:alpha', since: _t0), isNull);
    expect(unready.since(_t0), isEmpty);
    expect(await unready.verify('one.test'), isFalse);
    expect(unready.verifyCalls, isEmpty, reason: 'it asks nothing');
    unready.unsilence('one.test');
    unready.emit();
    await pumpEventQueue();
    expect(fired, 0, reason: 'a change before readiness is not heard');
    unready.makeReady();
    await pumpEventQueue();
    unready.emit();
    await pumpEventQueue();
    expect(fired, 1);
    expect(unready.latestFor('js:alpha', since: _t0), met.single);
    expect(unready.since(_t0), met);
    expect(unready.changes.isBroadcast, isTrue);
  });
}

/// A clearance that is never ready, as the app's is while its `init()` runs
/// and after one that failed. Whatever reads what only a ready clearance has,
/// its store, keys, solver or checks among it, is noted in [asked].
final class _NeverReady implements Clearance {
  /// What was read that only a ready clearance has, by name.
  final asked = <String>[];

  final _init = Completer<void>();

  /// Ends its `init()`, leaving it unready, as a failed one does.
  void endInit() => _init.complete();

  @override
  bool get isReady => false;

  @override
  Future<void> init() => _init.future;

  @override
  Never noSuchMethod(Invocation invocation) {
    asked.add('${invocation.memberName}');
    throw StateError('the clearance is not ready');
  }
}
