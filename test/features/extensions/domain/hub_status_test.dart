// The status line (plan 6C, §4): every row of its table, and that each comes
// before the next.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/common/extensions/host_checks.dart'
    show HostCheckState;
import 'package:skystream/features/extensions/domain/hub_facts.dart';
import 'package:skystream/features/extensions/domain/hub_status.dart';

import 'support/hub_shelf.dart';

final DateTime _now = DateTime.utc(2026, 12, 23, 12);
final DateTime _early = _now.subtract(const Duration(hours: 2));
final DateTime _old = _now.subtract(const Duration(days: 3));

HubStatus? _say(ShelfView? shelf, [HubFacts facts = const HubFacts()]) =>
    hubStatusOf(shelf: shelf, facts: facts, now: _now);

HubPassResult _ended({
  DateTime? at,
  HubAsker asker = HubAsker.person,
  String? only,
  bool here = true,
  bool stopped = false,
  int updated = 0,
  int fresh = 0,
  int repositories = 0,
  Set<String> failed = const {},
  bool reachedNothing = false,
}) => HubPassResult(
  asker: asker,
  at: at ?? _now,
  only: only,
  here: here,
  stopped: stopped,
  updated: updated,
  fresh: fresh,
  repositories: repositories,
  failed: failed,
  reachedNothing: reachedNothing,
);

final _noHost = faultOf(CatalogFaultCode.noHost, host: 'a.test');

/// What makes each row of the table apply, from the first to the last.
enum _Row { safeStart, off, running, offline, waits, failed, ended }

/// A hub where each of [rows] applies.
HubStatus? _with(Set<_Row> rows) => _say(
  shelfOf(
    installed: [
      installedOf(
        'x',
        from: 'a',
        failure: rows.contains(_Row.waits)
            ? failureOf(
                ExtensionFailureKinds.update,
                CatalogFaultCode.serverError,
                attempts: 2,
              )
            : null,
      ),
    ],
    repositories: [
      repositoryOf(
        'a',
        checkedAt: _old,
        fault: rows.contains(_Row.failed) ? _noHost : null,
      ),
      repositoryOf('b', checkedAt: _early),
    ],
  ),
  HubFacts(
    safeStart: rows.contains(_Row.safeStart),
    isOff: rows.contains(_Row.off),
    pass: HubPass(
      run: rows.contains(_Row.running)
          ? const HubPassRun(asker: HubAsker.app, checked: 1, total: 2)
          : null,
      last: rows.contains(_Row.offline) || rows.contains(_Row.ended)
          ? _ended(reachedNothing: rows.contains(_Row.offline), updated: 2)
          : null,
    ),
  ),
);

final Map<_Row, HubStatus> _says = {
  _Row.safeStart: const HubSafeStart(),
  _Row.off: const HubPaused(),
  _Row.running: const HubChecking(checked: 1, total: 2),
  _Row.offline: const HubOffline(),
  _Row.waits: HubNeedsPerson(1, checkedAt: _old),
  _Row.failed: HubNotChecked(
    1,
    only: const HubName(name: 'a', host: 'a.test'),
    checkedAt: _old,
  ),
  _Row.ended: HubBrought(updated: 2, fresh: 0, at: _now),
};

void main() {
  group('the table', () {
    for (final row in _Row.values) {
      test('${row.name} alone', () => expect(_with({row}), _says[row]));
      if (row != _Row.values.last) {
        final next = _Row.values[row.index + 1];
        test('${row.name} comes before ${next.name}', () {
          expect(_with({row, next}), _says[row]);
        });
      }
      test('${row.name} comes before everything after it', () {
        expect(_with({..._Row.values.skip(row.index)}), _says[row]);
      });
    }

    test('none of them: updates come by themselves', () {
      expect(_with({}), HubAtRest(checkedAt: _old));
    });

    test('only safe start and a system that is off take the button away', () {
      for (final MapEntry(key: row, value: says) in _says.entries) {
        expect(
          says.offersCheck,
          row != _Row.safeStart && row != _Row.off,
          reason: row.name,
        );
      }
      expect(const HubAtRest().offersCheck, isTrue);
    });
  });

  group('while a pass runs', () {
    HubStatus? running(HubPassRun run) =>
        _say(shelfOf(), HubFacts(pass: HubPass(run: run)));

    test('one that waits for its turn is checking, without a number', () {
      expect(
        running(
          const HubPassRun(asker: HubAsker.person, waiting: true, total: 4),
        ),
        const HubChecking(),
      );
    });

    test('one that began once more, for a person, is checking, though it has '
        'updated something before', () {
      expect(
        running(
          HubPassRun(
            asker: HubAsker.person,
            items: {idOf('x'): const HubPassItem(version: '2', done: true)},
          ),
        ),
        const HubChecking(),
      );
    });

    test('it counts repositories, then what it updates', () {
      const item = HubPassItem(version: '2');
      expect(
        running(
          HubPassRun(
            asker: HubAsker.person,
            checked: 3,
            total: 12,
            items: {idOf('x'): item},
          ),
        ),
        const HubChecking(checked: 3, total: 12),
      );
      expect(
        running(const HubPassRun(asker: HubAsker.app, checked: 12, total: 12)),
        const HubChecking(checked: 12, total: 12),
      );
      expect(
        running(
          HubPassRun(
            asker: HubAsker.person,
            checked: 12,
            total: 12,
            items: {
              idOf('x'): const HubPassItem(version: '2', done: true),
              idOf('y'): item,
            },
          ),
        ),
        const HubUpdating(2),
      );
    });

    test('a reading of lists nobody has read counts them too, and before '
        'the shelf has said anything', () {
      expect(
        hubStatusOf(
          shelf: null,
          facts: const HubFacts(
            pass: HubPass(
              run: HubPassRun(asker: HubAsker.page, checked: 1, total: 10),
            ),
          ),
          now: _now,
        ),
        const HubChecking(checked: 1, total: 10),
      );
    });
  });

  group('offline', () {
    HubStatus? after(
      HubPassResult last, {
      CatalogFault? fault,
      List<ShelfRepository> more = const [],
    }) => _say(
      shelfOf(
        repositories: [
          repositoryOf('a', checkedAt: _early, fault: fault ?? _noHost),
          ...more,
        ],
      ),
      HubFacts(pass: HubPass(last: last)),
    );
    final notChecked = isA<HubNotChecked>().having(
      (one) => (one.count, one.checkedAt),
      'its count and its time',
      (1, _early),
    );

    test('a check that reached nothing says so, for some minutes also to who '
        'comes later', () {
      expect(after(_ended(reachedNothing: true)), const HubOffline());
      HubStatus? later(Duration ago) => after(
        _ended(
          at: _now.subtract(ago),
          reachedNothing: true,
          here: false,
          asker: HubAsker.app,
        ),
      );
      expect(later(Duration.zero), const HubOffline());
      expect(later(hubOfflineAge), const HubOffline());
      expect(
        later(hubOfflineAge + const Duration(seconds: 1)),
        notChecked,
        reason: 'nobody knows by now: it says when the lists were looked at',
      );
      expect(later(const Duration(hours: 10)), notChecked);
    });

    test('to the person who saw it end it stays, until they go', () {
      final at = _now.subtract(const Duration(hours: 1));
      expect(after(_ended(at: at, reachedNothing: true)), const HubOffline());
      expect(
        after(_ended(at: at, reachedNothing: true, here: false)),
        notChecked,
        reason: 'they come back',
      );
    });

    test('not once a repository has answered since', () {
      final last = _ended(at: _early, reachedNothing: true);
      ShelfRepository added(DateTime? at, {bool enabled = true}) =>
          repositoryOf('b', checkedAt: at, enabled: enabled);
      expect(after(last, more: [added(_now)]), notChecked);
      expect(
        after(last, more: [added(_old)]),
        const HubOffline(),
        reason: 'the shelf has not read yet that its check failed',
      );
      expect(after(last, more: [added(null)]), const HubOffline());
      expect(
        after(last, more: [added(_now, enabled: false)]),
        const HubOffline(),
      );
    });

    test('one repository that was tried again says nothing of the others', () {
      expect(
        after(_ended(reachedNothing: true, only: tokenOf('a'))),
        isA<HubNotChecked>(),
      );
    });

    test('a server that answers with an error was reached', () {
      for (final (code, status) in [
        (CatalogFaultCode.notFound, 404),
        (CatalogFaultCode.timeout, 408),
        (CatalogFaultCode.webPage, null),
      ]) {
        expect(
          after(
            _ended(reachedNothing: true),
            fault: faultOf(code, number: status),
          ),
          isA<HubNotChecked>(),
          reason: '$code',
        );
      }
    });

    test('a line that nothing safe comes over is none', () {
      expect(
        after(
          _ended(reachedNothing: true),
          fault: faultOf(CatalogFaultCode.insecure),
        ),
        const HubOffline(),
      );
    });

    test('a check that was given up says nothing', () {
      expect(
        after(_ended(reachedNothing: true, stopped: true)),
        isA<HubNotChecked>(),
      );
    });
  });

  group('a Wi-Fi that wants a sign-in', () {
    HubStatus? of(
      CatalogFault fault, {
      bool enabled = true,
      HubPass pass = const HubPass(),
    }) => _say(
      shelfOf(
        repositories: [
          repositoryOf('a', checkedAt: _early, fault: fault, enabled: enabled),
          repositoryOf('b', checkedAt: _early),
        ],
      ),
      HubFacts(wantsSignIn: true, pass: pass),
    );

    test('stands over lists that did not come for it, before "offline"', () {
      final webPage = faultOf(CatalogFaultCode.webPage, host: 'a.test');
      expect(of(_noHost), const HubWantsSignIn());
      expect(of(webPage), const HubWantsSignIn());
      expect(
        of(_noHost, pass: HubPass(last: _ended(reachedNothing: true))),
        const HubWantsSignIn(),
      );
    });

    test('says nothing of a list whose host answered, of one that is off, and '
        'while a check runs', () {
      expect(
        of(faultOf(CatalogFaultCode.notFound, number: 404)),
        isA<HubNotChecked>(),
      );
      expect(of(_noHost, enabled: false), isNot(const HubWantsSignIn()));
      expect(
        of(
          _noHost,
          pass: const HubPass(
            run: HubPassRun(asker: HubAsker.app, checked: 1, total: 2),
          ),
        ),
        isA<HubChecking>(),
      );
    });

    test('may lie behind a list that is on, and an update, but not behind an '
        'extension that does not load', () {
      final down = faultOf(CatalogFaultCode.serverError, number: 503);
      bool may({CatalogFault? list, bool enabled = true, ShelfFailure? of}) =>
          hubMayWantSignIn(
            shelfOf(
              installed: [installedOf('x', from: 'a', failure: of)],
              repositories: [repositoryOf('a', fault: list, enabled: enabled)],
            ),
          );
      expect(hubMayWantSignIn(null), isFalse);
      expect(may(), isFalse);
      expect(may(list: _noHost), isTrue);
      expect(may(list: down), isFalse);
      expect(may(list: _noHost, enabled: false), isFalse);
      expect(
        may(
          of: failureOf(ExtensionFailureKinds.update, CatalogFaultCode.noHost),
        ),
        isTrue,
      );
      expect(
        may(of: failureOf(ExtensionFailureKinds.load, CatalogFaultCode.noHost)),
        isFalse,
      );
    });
  });

  group('what waits for the person', () {
    HubStatus? of(
      List<ShelfInstalled> installed, {
      Map<String, HubCheck> checks = const {},
      List<ShelfRepository>? repositories,
    }) => _say(
      shelfOf(
        installed: installed,
        repositories: repositories ?? [repositoryOf('a', checkedAt: _early)],
      ),
      HubFacts(checks: checks),
    );
    Matcher count(int count) =>
        equals(HubNeedsPerson(count, checkedAt: _early));
    final none = HubAtRest(checkedAt: _early);

    test('an update from its second failure in a row', () {
      ShelfInstalled failed(int attempts) => installedOf(
        'x',
        from: 'a',
        failure: failureOf(
          ExtensionFailureKinds.update,
          CatalogFaultCode.serverError,
          attempts: attempts,
        ),
      );
      expect(of([failed(1)]), none);
      expect(of([failed(2)]), count(1));
    });

    test('an update that failed for good behind a site that nobody can pass, '
        'but not while its site is under way', () {
      for (final state in HostCheckState.values) {
        final wants = {
          HostCheckState.needsPerson,
          HostCheckState.stillNotCleared,
          HostCheckState.keepsAsking,
        }.contains(state);
        final site = HubCheck(host: 'site.test', state: state);
        final one = installedOf(
          'x',
          from: 'a',
          failure: failureOf(
            ExtensionFailureKinds.update,
            CatalogFaultCode.needsPerson,
            host: 'site.test',
            attempts: 3,
          ),
        );
        final checks = {site.host: site};
        expect(
          of([one], checks: checks),
          wants || !site.pending ? count(1) : none,
          reason: state.name,
        );
        expect(
          hubWaitsForPerson(one, HubSites(checks)),
          wants || !site.pending,
          reason: 'its row stands on top when it is counted, ${state.name}',
        );
      }
    });

    test('one that does not load from its second failure, or once it is '
        'refused, and only while it is on', () {
      ShelfInstalled broken({
        int attempts = 1,
        CatalogFaultCode code = CatalogFaultCode.loadFailed,
        bool enabled = true,
      }) => installedOf(
        'x',
        from: 'a',
        enabled: enabled,
        failure: failureOf(
          ExtensionFailureKinds.load,
          code,
          attempts: attempts,
        ),
      );
      expect(of([broken()]), none);
      expect(of([broken(attempts: 2)]), count(1));
      expect(of([broken(code: CatalogFaultCode.hung)]), count(1));
      expect(of([broken(attempts: 2, enabled: false)]), none);
    });

    test('missing files once they could not be fetched, or when no pass can '
        'fetch them', () {
      ShelfInstalled missing({
        int attempts = 1,
        String? from = 'a',
        bool own = true,
        bool nowhere = false,
      }) => installedOf(
        'x',
        from: from,
        own: own,
        listedNowhere: nowhere,
        filesMissing: true,
        failure: failureOf(
          ExtensionFailureKinds.install,
          CatalogFaultCode.filesMissing,
          attempts: attempts,
        ),
      );
      expect(of([missing()]), none);
      expect(of([missing(attempts: 2)]), count(1));
      expect(of([missing(from: null, nowhere: true)]), count(1));
      expect(of([missing(own: false)]), count(1));
      expect(of([missing(from: null)]), none, reason: "isn't known yet");
    });

    test('a site once, whatever waits for it', () {
      final checks = checksOf(
        'site.test',
        HostCheckState.needsPerson,
        met: {'x', 'y'},
      );
      expect(
        of(
          [installedOf('x', from: 'a'), installedOf('y', from: 'a')],
          checks: checks,
          repositories: [
            repositoryOf(
              'a',
              checkedAt: _early,
              fault: faultOf(CatalogFaultCode.needsPerson, host: 'site.test'),
            ),
          ],
        ),
        count(1),
      );
    });

    test('a site of a stored fault, which this launch knows nothing of', () {
      expect(
        of(
          const [],
          repositories: [
            repositoryOf(
              'a',
              checkedAt: _early,
              fault: faultOf(CatalogFaultCode.needsPerson, host: 'site.test'),
            ),
          ],
        ),
        count(1),
      );
    });

    test('of two sites of one extension, the one the person can pass', () {
      HubCheck met(String host, HostCheckState state) =>
          HubCheck(host: host, state: state, extensions: {idOf('x')});
      final sites = [
        met('a.site.test', HostCheckState.blocked),
        met('b.site.test', HostCheckState.needsPerson),
      ];
      for (final order in [sites, sites.reversed]) {
        expect(
          of(
            [installedOf('x', from: 'a')],
            checks: {for (final one in order) one.host: one},
          ),
          count(1),
        );
      }
    });

    test('no site of a repository that is off', () {
      ShelfRepository behind({required bool enabled}) => repositoryOf(
        'b',
        checkedAt: _early,
        enabled: enabled,
        fault: faultOf(CatalogFaultCode.needsPerson, host: 'site.test'),
      );
      HubStatus? say(ShelfRepository one) => of(
        const [],
        repositories: [
          repositoryOf('a', checkedAt: _early),
          one,
        ],
      );
      expect(say(behind(enabled: true)), count(1));
      expect(say(behind(enabled: false)), none);
    });

    test('no site that is under way, that nobody can pass, or of one that is '
        'off or not installed', () {
      for (final state in HostCheckState.values) {
        final wants = {
          HostCheckState.needsPerson,
          HostCheckState.stillNotCleared,
          HostCheckState.keepsAsking,
        }.contains(state);
        expect(
          of([
            installedOf('x', from: 'a'),
          ], checks: checksOf('site.test', state, met: {'x'})),
          wants ? count(1) : none,
          reason: state.name,
        );
      }
      final checks = checksOf(
        'site.test',
        HostCheckState.needsPerson,
        met: {'x'},
      );
      expect(
        of([installedOf('x', from: 'a', enabled: false)], checks: checks),
        none,
      );
      expect(of([installedOf('y', from: 'a')], checks: checks), none);
    });

    test('a failure the person saw themselves is not counted', () {
      expect(
        _say(
          shelfOf(repositories: [repositoryOf('a', checkedAt: _early)]),
          HubFacts(
            work: {
              idOf('x'): HubWorkFailed(
                action: HubAction.install,
                fault: faultOf(CatalogFaultCode.serverError),
              ),
            },
          ),
        ),
        none,
      );
    });
  });

  group('repositories that failed', () {
    test('one by its name, several by their number, one that is off not', () {
      final shelf = shelfOf(
        repositories: [
          repositoryOf('a', checkedAt: _early, fault: _noHost, named: false),
          repositoryOf('b', checkedAt: _early, fault: _noHost, enabled: false),
        ],
      );
      final one = _say(shelf)! as HubNotChecked;
      expect((one.count, one.only?.shown), (1, 'a.test'));
      final two = _say(
        shelfOf(
          repositories: [
            for (final name in ['a', 'b'])
              repositoryOf(name, checkedAt: _early, fault: _noHost),
          ],
        ),
      );
      expect(two, HubNotChecked(2, checkedAt: _early));
    });
  });

  group('after a check', () {
    HubStatus? after(HubPassResult last, {ShelfInstalled? one}) => _say(
      shelfOf(
        installed: [one ?? installedOf('x', from: 'a')],
        repositories: [repositoryOf('a', checkedAt: _early)],
      ),
      HubFacts(pass: HubPass(last: last)),
    );

    test('what it brought, new ones too', () {
      expect(
        after(_ended(updated: 2, fresh: 3)),
        HubBrought(updated: 2, fresh: 3, at: _now),
      );
      expect(
        after(_ended(fresh: 3)),
        HubBrought(updated: 0, fresh: 3, at: _now),
      );
      // A collection's, whose extensions count as seen.
      expect(
        after(_ended(repositories: 2)),
        HubBrought(updated: 0, fresh: 0, repositories: 2, at: _now),
      );
    });

    test('a repository that an extension added since: when it was checked', () {
      HubStatus? withOne({required DateTime checkedAt}) => _say(
        shelfOf(
          repositories: [
            repositoryOf('a', checkedAt: _early),
            repositoryOf('b', checkedAt: checkedAt),
          ],
        ),
        HubFacts(
          pass: HubPass(last: _ended()),
          addedBy: {tokenOf('b'): 'nimbus'},
        ),
      );
      final late = _now.add(const Duration(seconds: 5));
      expect(withOne(checkedAt: late), isA<HubAtRest>());
      expect(withOne(checkedAt: _early), isA<HubUpToDate>());
    });

    test('nothing to do: up to date', () {
      expect(after(_ended()), HubUpToDate(checkedAt: _early));
    });

    test('it never says "up to date" of what is not', () {
      final rest = HubAtRest(checkedAt: _early);
      expect(after(_ended(only: tokenOf('a'))), rest);
      expect(after(_ended(failed: {tokenOf('a')})), rest);
      expect(after(_ended(here: false)), rest);
      expect(after(_ended(stopped: true)), rest);
      expect(
        after(
          _ended(),
          one: installedOf(
            'x',
            from: 'a',
            failure: failureOf(
              ExtensionFailureKinds.update,
              CatalogFaultCode.serverError,
            ),
          ),
        ),
        rest,
      );
      expect(
        after(
          _ended(),
          one: installedOf('x', from: 'a', offered: '2'),
        ),
        rest,
      );
      expect(
        after(_ended(), one: installedOf('x', from: 'a', filesMissing: true)),
        rest,
        reason: 'its files are missing, and the next pass gets them',
      );
    });
  });

  group('whether the hub looks again by itself', () {
    bool due(List<ShelfRepository> repositories, {HubPassResult? last}) =>
        hubIsCheckDue(
          shelf: shelfOf(repositories: repositories),
          last: last,
          now: _now,
        );
    ShelfRepository read({DateTime? at, CatalogFault? fault}) =>
        repositoryOf('a', checkedAt: at ?? _early, fault: fault);
    ShelfRepository unread({DateTime? at, CatalogFault? fault}) =>
        repositoryOf('b', items: null, checkedAt: at, fault: fault);

    test('after a day, or when nothing was checked yet', () {
      expect(due([read()]), isFalse);
      expect(due([read(at: _old)]), isTrue);
      expect(due([repositoryOf('a')]), isTrue);
      expect(
        due([read(at: _old)], last: _ended()),
        isFalse,
        reason: 'the shelf tells of a check a moment after the pass',
      );
      expect(due([read(at: _old)], last: _ended(at: _old)), isTrue);
      expect(
        due([read(at: _old)], last: _ended(only: tokenOf('a'))),
        isTrue,
        reason: 'one repository is not all of them',
      );
    });

    test('lists that nobody has read are no reason', () {
      expect(due([unread()]), isFalse);
      expect(due([unread(at: _early, fault: _noHost)]), isFalse);
      expect(
        due([
          unread(at: _early, fault: _noHost),
        ], last: _ended(reachedNothing: true, here: false)),
        isFalse,
      );
    });

    test('a check that reached nobody is not the one of the day', () {
      HubPassResult nobody({required bool here}) =>
          _ended(at: _early, reachedNothing: true, here: here);
      expect(due([read(fault: _noHost)], last: nobody(here: false)), isTrue);
      expect(
        due([read(fault: _noHost)], last: nobody(here: true)),
        isFalse,
        reason: 'the person saw it end',
      );
      expect(
        due([
          read(fault: _noHost),
          repositoryOf('b', checkedAt: _now),
        ], last: nobody(here: false)),
        isTrue,
        reason: 'one that was added since says nothing of the others',
      );
    });

    test('after a start the shelf alone tells of it', () {
      expect(due([read(fault: _noHost)]), isTrue);
      expect(
        due([read(fault: _noHost), repositoryOf('b', checkedAt: _early)]),
        isFalse,
        reason: 'one host is gone, the others answered',
      );
      expect(
        due([read(fault: faultOf(CatalogFaultCode.notFound, number: 404))]),
        isFalse,
        reason: 'its host answered',
      );
      expect(
        due([
          read(),
          repositoryOf('b', checkedAt: _old, fault: _noHost, enabled: false),
        ]),
        isFalse,
      );
    });
  });

  group('checked', () {
    test('is the oldest check, a failed one included, without those that are '
        'off or never were checked', () {
      final shelf = shelfOf(
        repositories: [
          repositoryOf('a', checkedAt: _early),
          repositoryOf('b', checkedAt: _old, fault: _noHost),
          repositoryOf('c', items: null),
          repositoryOf('d', checkedAt: DateTime.utc(2020), enabled: false),
        ],
      );
      expect(_say(shelf)!.checkedAt, _old);
    });

    test('ten repositories right after the import: not checked yet', () {
      expect(
        _say(
          shelfOf(
            repositories: [
              for (var i = 0; i < 10; i++)
                repositoryOf('r$i', items: null, named: false),
            ],
          ),
        ),
        const HubAtRest(),
      );
    });
  });

  test(
    'it says nothing before the lists are read, nor without a repository',
    () {
      expect(_say(null), isNull);
      expect(_say(shelfOf(repositories: null)), isNull);
      expect(_say(shelfOf()), isNull);
      expect(_say(null, const HubFacts(safeStart: true)), const HubSafeStart());
    },
  );

  test('two that say the same are equal', () {
    for (final row in _Row.values) {
      final (one, other) = (_with({row}), _with({row}));
      expect(one, other);
      expect(one.hashCode, other.hashCode);
    }
    expect(const HubUpdating(1), isNot(const HubUpdating(2)));
  });
}
