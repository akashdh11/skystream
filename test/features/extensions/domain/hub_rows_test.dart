// What a hub's rows say and offer (plan 6C, §4): the third line and the control
// by their table, a repository's row, and the sections around them.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId;
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/common/extensions/host_checks.dart'
    show HostCheckState;
import 'package:skystream/features/extensions/domain/fault_way.dart';
import 'package:skystream/features/extensions/domain/hub_facts.dart';
import 'package:skystream/features/extensions/domain/hub_rows.dart';
import 'package:skystream/features/extensions/domain/hub_system.dart';
import 'package:skystream/features/extensions/domain/hub_visit.dart';

import 'support/hub_shelf.dart';

const _none = HubNoControl();
final _down = faultOf(CatalogFaultCode.serverError, number: 503);
final DateTime _at = DateTime.utc(2026, 12, 23, 10);

/// The row of [one], listed by `a`, as the page of all that is installed is
/// opened.
HubExtensionRow _row(ShelfInstalled one, {HubFacts facts = const HubFacts()}) =>
    installedRowsOf(
      shelfOf(installed: [one], repositories: [repositoryOf('a')]),
      facts: facts,
    ).extension('x');

HubFacts _work(HubWork work) => HubFacts(work: {idOf('x'): work});

/// What makes each row of the table apply to an installed extension.
enum _Line { work, site, failed, load, off, newer, moved }

HubExtensionRow _with(Set<_Line> lines) => _row(
  installedOf(
    'x',
    version: '11',
    from: 'a',
    // One that is off doesn't load, and has no failure of it: `off` and `load`
    // meet only in a row that is out of date.
    enabled: !lines.contains(_Line.off),
    offered: lines.contains(_Line.newer) ? '12' : null,
    failure: lines.contains(_Line.failed)
        ? failureOf(ExtensionFailureKinds.update, CatalogFaultCode.serverError)
        : lines.contains(_Line.load)
        ? failureOf(
            ExtensionFailureKinds.load,
            CatalogFaultCode.loadFailed,
            words: 'no main',
          )
        : null,
  ),
  facts: HubFacts(
    work: {
      if (lines.contains(_Line.work))
        idOf('x'): const HubWorkRuns(action: HubAction.update, version: '12'),
    },
    checks: lines.contains(_Line.site)
        ? checksOf('site.test', HostCheckState.needsPerson, met: {'x'})
        : const {},
    newSources: lines.contains(_Line.moved) ? _movedTo('a') : const {},
  ),
);

/// A pass took the updates of `x` to [repository].
Map<ExtensionId, String> _movedTo(String repository) => {
  idOf('x'): tokenOf(repository),
};

/// What its row says of that.
HubNewSource _from(String repository) => HubNewSource(
  HubSource(
    token: tokenOf(repository),
    name: HubName.of(repositoryOf(repository)),
  ),
);

void main() {
  group('the third line and the control', () {
    final again = HubWay(
      FaultWay.retry,
      again: HubAgain.install,
      from: tokenOf('a'),
    );

    test('work: a spinner', () {
      for (final action in HubAction.values) {
        final row = _row(
          installedOf('x', from: 'a'),
          facts: _work(HubWorkRuns(action: action, version: '2')),
        );
        expect(row.note, HubWorking(action, version: '2'));
        expect(row.control, const HubBusy());
      }
    });

    test("a pass's update is work too", () {
      final row = _row(
        installedOf('x', from: 'a'),
        facts: HubFacts(
          pass: HubPass(
            run: HubPassRun(
              asker: HubAsker.app,
              items: {idOf('x'): const HubPassItem(version: '12')},
            ),
          ),
        ),
      );
      expect(row.note, const HubWorking(HubAction.update, version: '12'));
      expect(row.control, const HubBusy());
    });

    test('each row of the table comes before the next', () {
      final said = {
        _Line.work: const HubWorking(HubAction.update, version: '12'),
        _Line.site: const HubAtSite(
          host: 'site.test',
          state: HostCheckState.needsPerson,
        ),
        _Line.failed: HubFailed(
          HubTask.update,
          fault: faultOf(CatalogFaultCode.serverError),
        ),
        _Line.load: HubNotLoading(
          fault: faultOf(CatalogFaultCode.loadFailed),
          words: 'no main',
        ),
        _Line.off: const HubOff(),
        _Line.newer: const HubNewer('12'),
        _Line.moved: _from('a'),
      };
      for (final line in _Line.values) {
        expect(_with({line}).note, said[line], reason: line.name);
      }
      void before(_Line first, _Line second, HubNote says) => expect(
        _with({first, second}).note,
        says,
        reason: '${first.name} before ${second.name}',
      );
      before(_Line.work, _Line.site, said[_Line.work]!);
      before(_Line.site, _Line.failed, said[_Line.site]!);
      before(_Line.site, _Line.load, said[_Line.site]!);
      before(
        _Line.failed,
        _Line.newer,
        HubFailed(
          HubTask.update,
          fault: faultOf(CatalogFaultCode.serverError),
          version: '12',
        ),
      );
      before(_Line.failed, _Line.off, said[_Line.failed]!);
      before(_Line.load, _Line.newer, said[_Line.load]!);
      before(_Line.off, _Line.newer, said[_Line.off]!);
      for (final line in _Line.values) {
        if (line != _Line.moved) before(line, _Line.moved, said[line]!);
      }
      expect(_with({}).note, isNull, reason: 'the description');
      expect(_with({}).control, _none);
    });

    test('an old failure to load is past once it is switched off', () {
      expect(_with({_Line.load, _Line.off}).note, const HubOff());
    });

    test('saved settings are said, but for one that is off', () {
      HubNote? after({required bool enabled}) {
        final shelf = shelfOf(
          installed: [installedOf('x', from: 'a', enabled: enabled)],
          repositories: [repositoryOf('a')],
        );
        const saved = HubWorkDone(action: HubAction.save);
        return (InstalledSteps()..step(shelf))
            .step(shelf, facts: _work(saved))
            .extension('x')
            .note;
      }

      expect(after(enabled: true), const HubSaid(HubDone.saved));
      expect(after(enabled: false), const HubOff());
    });

    group('a new source of the updates, which a pass found by itself', () {
      final moved = HubFacts(newSources: _movedTo('a'));

      test('is said by its name, and leaves the control as it is', () {
        final plain = _row(installedOf('x', from: 'a'));
        final told = _row(installedOf('x', from: 'a'), facts: moved);
        expect(told.note, _from('a'));
        expect((plain.note, told.control), (null, plain.control));
      });

      test('is said once the person has read what was done with it', () {
        final shelf = shelfOf(
          installed: [installedOf('x', from: 'a')],
          repositories: [repositoryOf('a')],
        );
        final steps = InstalledSteps()..step(shelf);
        HubNote? after(HubWork? work) => steps
            .step(
              shelf,
              facts: HubFacts(
                newSources: _movedTo('a'),
                work: {idOf('x'): ?work},
              ),
            )
            .extension('x')
            .note;
        expect(
          after(const HubWorkDone(action: HubAction.save)),
          const HubSaid(HubDone.saved),
        );
        expect(
          installedRowsOf(shelf, facts: moved).extension('x').note,
          _from('a'),
          reason: 'the next visit',
        );
      });

      test('is not said of another source than the one it has now, nor of a '
          'copy that only stands in a list', () {
        expect(_row(installedOf('x', from: 'b'), facts: moved).note, isNull);
        expect(
          _row(installedOf('x', from: 'a', own: false), facts: moved).note,
          isNull,
        );
        expect(_row(installedOf('x'), facts: moved).note, isNull);
      });
    });

    test("a site's check: Verify, a spinner, and back", () {
      HubControl at(HostCheckState state) => _row(
        installedOf('x', from: 'a'),
        facts: HubFacts(checks: checksOf('site.test', state, met: {'x'})),
      ).control;
      const verify = HubWay(FaultWay.verify, host: 'site.test');
      expect(at(HostCheckState.needsPerson), verify);
      expect(at(HostCheckState.opening), const HubBusy());
      expect(at(HostCheckState.stillNotCleared), verify);
      expect(at(HostCheckState.blocked), _none);
      expect(at(HostCheckState.cleared), _none);
    });

    test('a browser too old for the check leads to a newer one, where a store '
        'has it, and keeps what failed for it', () {
      HubControl at({required bool canUpdate, bool isFailed = false}) => _row(
        installedOf(
          'x',
          from: 'a',
          failure: isFailed
              ? failureOf(
                  ExtensionFailureKinds.update,
                  CatalogFaultCode.needsPerson,
                  host: 'site.test',
                )
              : null,
        ),
        facts: HubFacts(
          checks: checksOf(
            'site.test',
            HostCheckState.outdated,
            met: {'x'},
            canUpdate: canUpdate,
          ),
        ),
      ).control;
      expect(at(canUpdate: true), const HubWay(FaultWay.browser));
      expect(at(canUpdate: false), _none);
      expect(
        at(canUpdate: true, isFailed: true),
        HubWay(FaultWay.browser, again: HubAgain.install, from: tokenOf('a')),
      );
      expect(at(canUpdate: false, isFailed: true), again);
    });

    test(
      'a passed check says nothing, and an install that failed for it can be '
      'tried again',
      () {
        final failed = _work(
          HubWorkFailed(
            action: HubAction.install,
            had: '1',
            fault: faultOf(CatalogFaultCode.needsPerson, host: 'site.test'),
          ),
        );
        HubExtensionRow at(Map<String, HubCheck> checks) => _row(
          installedOf('x', from: 'a', filesMissing: true),
          facts: HubFacts(work: failed.work, checks: checks),
        );
        expect(
          at(const {}).control,
          HubWay(
            FaultWay.verify,
            host: 'site.test',
            again: HubAgain.install,
            from: tokenOf('a'),
          ),
          reason: 'the check is not kept, the fault is',
        );
        final passed = at(checksOf('site.test', HostCheckState.cleared));
        expect(passed.note, isA<HubFailed>());
        expect(passed.control, again);
        final blocked = at(checksOf('site.test', HostCheckState.blocked));
        expect(blocked.note, isA<HubAtSite>());
        expect(blocked.control, again);
      },
    );

    test('a fault names the host that answered, a check its site', () {
      HubExtensionRow failed(String host) => _row(
        installedOf('x', from: 'a', filesMissing: true),
        facts: HubFacts(
          work: {
            idOf('x'): HubWorkFailed(
              action: HubAction.install,
              had: '1',
              fault: faultOf(CatalogFaultCode.needsPerson, host: host),
            ),
          },
          checks: checksOf('films.test', HostCheckState.opening),
        ),
      );
      const opening = HubAtSite(
        host: 'films.test',
        state: HostCheckState.opening,
      );
      expect(failed('films.test').note, opening);
      expect(failed('cdn.eu.films.test').note, opening);
      expect(
        failed('otherfilms.test').note,
        const HubAtSite(
          host: 'otherfilms.test',
          state: HostCheckState.needsPerson,
        ),
      );
    });

    test('a site nobody can pass does not hide a Retry that helps', () {
      final row = _row(
        installedOf(
          'x',
          from: 'a',
          failure: failureOf(
            ExtensionFailureKinds.update,
            CatalogFaultCode.serverError,
          ),
        ),
        facts: HubFacts(
          checks: checksOf('site.test', HostCheckState.blocked, met: {'x'}),
        ),
      );
      expect(row.note, isA<HubFailed>());
      expect(row.control, again);
    });

    test('missing files: Retry from its own repository, and from no other', () {
      HubExtensionRow missing({
        String? from = 'a',
        bool own = true,
        CatalogFaultCode code = CatalogFaultCode.filesMissing,
      }) => _row(
        installedOf(
          'x',
          from: from,
          own: own,
          filesMissing: true,
          failure: failureOf(ExtensionFailureKinds.install, code),
        ),
      );
      expect((missing().note! as HubFailed).task, HubTask.files);
      expect(missing().control, again);
      expect(missing(own: false).control, _none);
      expect(missing(from: null).control, _none);
      expect(missing(code: CatalogFaultCode.notFound).control, _none);
    });

    test('one that does not load: loaded again, or installed again when its '
        'download is damaged, or neither', () {
      HubExtensionRow broken(CatalogFaultCode code, {bool own = true}) => _row(
        installedOf(
          'x',
          from: 'a',
          own: own,
          failure: failureOf(ExtensionFailureKinds.load, code),
        ),
      );
      const load = HubWay(FaultWay.retry, again: HubAgain.load);
      expect(broken(CatalogFaultCode.loadFailed).control, load);
      expect(broken(CatalogFaultCode.timeout).control, load);
      expect(broken(CatalogFaultCode.loadFailed, own: false).control, load);
      expect(broken(CatalogFaultCode.badDownload).control, again);
      expect(broken(CatalogFaultCode.badDownload, own: false).control, _none);
      expect(broken(CatalogFaultCode.hung).control, _none);
    });

    test("GitHub blocked: Network, and what Retry would do beside it", () {
      final failed = HubWorkFailed(
        action: HubAction.install,
        had: '1',
        fault: faultOf(CatalogFaultCode.timeout, host: githubFileServer),
      );
      HubControl offered(bool offer) => _row(
        installedOf('x', from: 'a', filesMissing: true),
        facts: HubFacts(work: {idOf('x'): failed}, offerGithubProxy: offer),
      ).control;
      expect(
        offered(true),
        HubWay(FaultWay.network, again: HubAgain.install, from: tokenOf('a')),
      );
      expect(offered(false), again);
    });

    test('while the Wi-Fi wants a sign-in: that, with the way to it, where it '
        'may be why, and nothing else', () {
      HubExtensionRow now(CatalogFaultCode code, {bool wants = true}) => _row(
        installedOf(
          'x',
          from: 'a',
          failure: failureOf(ExtensionFailureKinds.update, code),
        ),
        facts: HubFacts(wantsSignIn: wants),
      );
      final row = now(CatalogFaultCode.noHost);
      expect((row.note! as HubFailed).fault, signInFault);
      expect((row.control as HubWay).way, FaultWay.signIn);
      for (final (code, wants) in [
        (CatalogFaultCode.noHost, false),
        (CatalogFaultCode.serverError, true),
      ]) {
        final row = now(code, wants: wants);
        expect((row.note! as HubFailed).fault.code, code);
        expect((row.control as HubWay).way, isNot(FaultWay.signIn));
      }
    });

    test("a person's failure is past once another version is installed", () {
      final failed = _work(
        HubWorkFailed(
          action: HubAction.update,
          version: '12',
          had: '11',
          fault: _down,
        ),
      );
      final same = _row(
        installedOf('x', version: '11', from: 'a'),
        facts: failed,
      );
      expect(same.note, HubFailed(HubTask.update, fault: _down, version: '12'));
      expect(same.control, again);
      expect(
        _row(
          installedOf('x', version: '12', from: 'a'),
          facts: failed,
        ).note,
        isNull,
      );
    });

    test('its files fetched once more in vain: past once they are there, of '
        'the same version too', () {
      final failed = _work(
        HubWorkFailed(action: HubAction.install, had: '1', fault: _down),
      );
      HubExtensionRow now({
        bool gone = false,
        String? failure,
        CatalogFaultCode code = CatalogFaultCode.badDownload,
      }) => _row(
        installedOf(
          'x',
          from: 'a',
          filesMissing: gone,
          failure: failure == null ? null : failureOf(failure, code),
        ),
        facts: failed,
      );
      const install = HubTask.install;
      expect(now(gone: true).note, HubFailed(install, fault: _down));
      for (final kind in [
        ExtensionFailureKinds.load,
        ExtensionFailureKinds.install,
      ]) {
        final still = now(failure: kind).note;
        expect(still, HubFailed(install, fault: _down), reason: kind);
      }
      expect(now().note, isNull);
      expect(now().control, _none);
      // What is said then is the update's own failure.
      expect(
        now(failure: ExtensionFailureKinds.update).note,
        isA<HubFailed>().having((note) => note.task, 'task', HubTask.update),
      );
      // They came, and their script doesn't load: its Retry loads it.
      final loads = now(
        failure: ExtensionFailureKinds.load,
        code: CatalogFaultCode.loadFailed,
      );
      expect(loads.note, isNot(HubFailed(install, fault: _down)));
      expect(loads.control, const HubWay(FaultWay.retry, again: HubAgain.load));
    });

    test('another repository\'s copy that failed to come is still said, '
        'whatever is there', () {
      final rows = installedRowsOf(
        shelfOf(
          installed: [installedOf('x', from: 'a')],
          repositories: [
            repositoryOf('a', items: [itemOf('x')]),
            repositoryOf('b', items: [itemOf('x')]),
          ],
        ),
        facts: _work(
          HubWorkFailed(
            action: HubAction.install,
            from: tokenOf('b'),
            had: '1',
            fault: _down,
          ),
        ),
      );
      expect(
        rows.extension('x').note,
        HubFailed(HubTask.install, fault: _down),
      );
    });

    test('a removal that failed can be tried again', () {
      final row = _row(
        installedOf('x', from: 'a'),
        facts: _work(
          HubWorkFailed(action: HubAction.remove, had: '1', fault: _down),
        ),
      );
      expect(row.note, HubFailed(HubTask.remove, fault: _down));
      expect(row.control, const HubWay(FaultWay.retry, again: HubAgain.remove));
    });

    test('safe start offers nothing, and says what is there all the same', () {
      final shelf = shelfOf(
        installed: [
          installedOf(
            'x',
            from: 'a',
            failure: failureOf(
              ExtensionFailureKinds.update,
              CatalogFaultCode.serverError,
            ),
          ),
        ],
        repositories: [
          repositoryOf('a', items: [itemOf('n', isNew: true)], fault: _down),
        ],
      );
      const facts = HubFacts(safeStart: true);
      final installed = installedRowsOf(shelf, facts: facts);
      expect(installed.extension('x').note, isA<HubFailed>());
      final sections = [
        ...installed.sections,
        ...rowsOf(shelf, facts: facts).sections,
        ...hubRepositoryOf(
          tokenOf('a'),
          system: HubSystem.skystream,
          shelf: shelf,
          facts: facts,
        ).rows.sections,
      ];
      expect(sections, hasLength(3));
      for (final section in sections) {
        for (final row in section.rows) {
          expect(row.control, _none, reason: section.kind.name);
        }
      }
    });
  });

  group('the gear', () {
    HubFacts known(bool? has, {HubWork? work, bool safeStart = false}) =>
        HubFacts(
          settings: {idOf('x'): ?has},
          work: {idOf('x'): ?work},
          safeStart: safeStart,
        );

    test('stands where there is something to set, and nowhere else', () {
      final own = installedOf('x', from: 'a');
      expect(_row(own, facts: known(true)).control, const HubSettings());
      expect(_row(own, facts: known(false)).control, _none);
      expect(_row(own, facts: known(null)).control, _none);
      expect(_row(own, facts: known(true, safeStart: true)).control, _none);
      final off = _row(
        installedOf('x', from: 'a', enabled: false),
        facts: known(true),
      );
      expect((off.note, off.control), (const HubOff(), const HubSettings()));
      // Not on one that isn't installed.
      final listed = hubRepositoryOf(
        tokenOf('a'),
        system: HubSystem.skystream,
        shelf: shelfOf(
          repositories: [
            repositoryOf('a', items: [itemOf('x')]),
          ],
        ),
        facts: known(true),
      ).rows.listed('a', 'x');
      expect(listed.control, isA<HubInstall>());
    });

    test('gives way to work, to Verify and to Retry', () {
      final own = installedOf('x', from: 'a');
      expect(
        _row(
          own,
          facts: known(true, work: const HubWorkRuns(action: HubAction.update)),
        ).control,
        const HubBusy(),
      );
      expect(
        _row(
          own,
          facts: HubFacts(
            settings: {idOf('x'): true},
            checks: checksOf(
              'site.test',
              HostCheckState.needsPerson,
              met: {'x'},
            ),
          ),
        ).control,
        isA<HubWay>(),
      );
      expect(
        _row(
          installedOf(
            'x',
            from: 'a',
            failure: failureOf(
              ExtensionFailureKinds.load,
              CatalogFaultCode.loadFailed,
            ),
          ),
          facts: known(true),
        ).control,
        isA<HubWay>(),
      );
    });

    test('goes with one that was just removed, before the shelf says it', () {
      final shelf = shelfOf(
        installed: [installedOf('x', from: 'a')],
        repositories: [repositoryOf('a')],
      );
      final steps = InstalledSteps()..step(shelf, facts: known(true));
      final row = steps
          .step(
            shelf,
            facts: known(
              true,
              work: const HubWorkDone(action: HubAction.remove),
            ),
          )
          .extension('x');
      expect(row.note, const HubSaid(HubDone.removed));
      expect(row.control, _none);
    });
  });

  group('the switch', () {
    HubSwitch? toggleOf(HubFacts facts) =>
        _row(installedOf('x', from: 'a'), facts: facts).toggle;

    test('stands on all that is installed, whatever the row says besides, and '
        'on nothing else', () {
      const on = HubSwitch(isOn: true);
      for (final lines in [
        for (final line in _Line.values)
          if (line != _Line.off) {line},
      ]) {
        expect(_with(lines).toggle, on, reason: '$lines');
      }
      expect(_with({_Line.off}).toggle, const HubSwitch(isOn: false));
      expect(toggleOf(const HubFacts(isOff: true)), on);
      expect(toggleOf(const HubFacts(safeStart: true)), on);
      final listed = hubRepositoryOf(
        tokenOf('a'),
        system: HubSystem.skystream,
        shelf: shelfOf(
          repositories: [
            repositoryOf('a', items: [itemOf('x')]),
          ],
        ),
        facts: const HubFacts(),
      ).rows.listed('a', 'x');
      expect(listed.toggle, isNull);
    });

    test('says what was pressed at once, and "Off" with it', () {
      final off = _row(
        installedOf('x', from: 'a', offered: '2'),
        facts: HubFacts(switched: {idOf('x'): false}),
      );
      expect(
        (off.toggle, off.note, off.control),
        (const HubSwitch(isOn: false), const HubOff(), _none),
      );
      // It is still installed, and counted so.
      expect(off.isThere, isTrue);
      final on = _row(
        installedOf('x', from: 'a', enabled: false),
        facts: HubFacts(switched: {idOf('x'): true}),
      );
      expect((on.toggle, on.note), (const HubSwitch(isOn: true), null));
    });

    test('goes as soon as it is being removed', () {
      expect(
        toggleOf(_work(const HubWorkRuns(action: HubAction.remove))),
        isNull,
      );
      expect(
        toggleOf(_work(const HubWorkRuns(action: HubAction.update))),
        const HubSwitch(isOn: true),
      );
    });
  });

  test('a newer version is offered from its own repository, and not while the '
      'system is off or after a safe start', () {
    final own = installedOf('x', from: 'a', offered: '12');
    expect(_row(own).control, HubUpdate('12', from: tokenOf('a')));
    // The gear gives way to it.
    expect(
      _row(own, facts: HubFacts(settings: {idOf('x'): true})).control,
      isA<HubUpdate>(),
    );
    expect(_row(own, facts: const HubFacts(isOff: true)).control, _none);
    expect(_row(own, facts: const HubFacts(safeStart: true)).control, _none);
  });

  group('an extension', () {
    test('its version is the one installed, whatever its list has', () {
      final row = _row(
        installedOf('x', version: '11', from: 'a', listed: '12'),
      );
      expect((row.installed, row.version), ('11', '11'));
    });

    test('"Not in any repository" is said of no other than those nobody '
        'lists', () {
      final unknown = _row(installedOf('x'));
      expect((unknown.source, unknown.isUnlisted), (null, false));
      final listed = _row(installedOf('x', from: 'a'));
      expect((listed.source?.name.shown, listed.isUnlisted), ('a', false));
      final nowhere = _row(installedOf('x', listedNowhere: true));
      expect((nowhere.source, nowhere.isUnlisted), (null, true));
    });

    test('only Off and Removed are faded', () {
      expect(_with({}).isFaded, isFalse);
      expect(_with({_Line.off}).isFaded, isTrue);
      expect(_with({_Line.off, _Line.work}).isFaded, isFalse);
    });
  });

  group("a repository's row", () {
    HubRepositoryRow row(
      ShelfRepository one, {
      List<ShelfInstalled> installed = const [],
      HubFacts facts = const HubFacts(),
    }) => rowsOf(
      shelfOf(installed: installed, repositories: [one]),
      facts: facts,
    ).repository('a');

    test('never read, empty and failed are three things', () {
      final unread = row(repositoryOf('a', items: null));
      expect((unread.state, unread.lists), (HubListState.unread, null));
      final empty = row(repositoryOf('a', checkedAt: _at));
      expect((empty.state, empty.lists), (HubListState.empty, 0));
      final failed = row(
        repositoryOf('a', items: null, fault: _down, checkedAt: _at),
      );
      expect((failed.state, failed.lists), (HubListState.failed, null));
      expect(failed.checkedAt, _at);
      expect(failed.fault, _down);
    });

    test('one that failed keeps what it listed before, and is checked again '
        'alone', () {
      final failed = row(repositoryOf('a', items: [itemOf('x')], fault: _down));
      expect((failed.state, failed.lists), (HubListState.failed, 1));
      expect(
        failed.control,
        const HubWay(FaultWay.retry, again: HubAgain.check),
      );
      final running = row(
        repositoryOf('a', fault: _down),
        facts: HubFacts(
          pass: HubPass(
            run: HubPassRun(
              asker: HubAsker.person,
              only: tokenOf('a'),
              waiting: true,
            ),
          ),
        ),
      );
      expect(running.control, const HubBusy());
    });

    test('it counts what is installed from it, and what is new', () {
      final one = row(
        repositoryOf(
          'a',
          items: [
            itemOf('x'),
            itemOf('y'),
            itemOf('z'),
            itemOf('n', isNew: true),
          ],
          from: 'All',
        ),
        installed: [
          installedOf('x', from: 'a'),
          installedOf('y', from: 'b'),
          installedOf('z', from: 'a', own: false),
        ],
      );
      expect(one.state, HubListState.listed);
      expect((one.lists, one.installed, one.fresh, one.from), (4, 1, 1, 'All'));
      expect(one.control, _none);
    });

    test('its site wants a person', () {
      final fault = faultOf(CatalogFaultCode.needsPerson, host: 'a.test');
      final waiting = row(repositoryOf('a', fault: fault));
      expect(waiting.site?.state, HostCheckState.needsPerson);
      expect(
        waiting.control,
        const HubWay(FaultWay.verify, host: 'a.test', again: HubAgain.check),
      );
      final open = row(
        repositoryOf('a', fault: fault),
        facts: HubFacts(checks: checksOf('a.test', HostCheckState.opening)),
      );
      expect(open.control, const HubBusy());
      final passed = row(
        repositoryOf('a', fault: fault),
        facts: HubFacts(checks: checksOf('a.test', HostCheckState.cleared)),
      );
      expect(passed.site, isNull);
      expect(
        passed.control,
        const HubWay(FaultWay.retry, again: HubAgain.check),
      );
    });

    test('without a name it is its host, and on GitHub the owner and the '
        'repository', () {
      HubName named(String url, String host) =>
          row(repositoryOf('a', named: false, url: url, host: host)).name;
      expect(named(addressOf('a'), 'a.test').shown, 'a.test');
      const path = 'someone/films.repo/k3y7q2m9x/repo.json?token=k3y7q2m9x';
      expect(
        named('https://$githubFileServer/$path', githubFileServer).shown,
        'someone/films.repo',
      );
      expect(
        named('https://$githubFileServer/repo.json', githubFileServer).shown,
        githubFileServer,
      );
      // One with a name says that, and where it is only where it is asked.
      final called = row(
        repositoryOf(
          'a',
          url: 'https://$githubFileServer/$path',
          host: githubFileServer,
        ),
      ).name;
      expect(called.shown, 'a');
      expect(called.place, 'someone/films.repo');
      expect(named(addressOf('a'), 'a.test').place, 'a.test');
    });

    test('a collection stands after the repositories, and says how many it '
        'follows, or that nobody has read it', () {
      final rows = rowsOf(
        shelfOf(
          repositories: [
            collectionOf('all'),
            repositoryOf('a'),
            collectionOf('more', follows: null),
          ],
        ),
      );
      expect(rows.keys(HubSectionKind.repositories), [tokenOf('a')]);
      expect(rows.keys(HubSectionKind.collections), [
        tokenOf('all'),
        tokenOf('more'),
      ]);
      final all = rows.repository('all');
      expect((all.isCollection, all.state), (true, HubListState.listed));
      expect(all.lists, 5);
      expect(rows.repository('more').state, HubListState.unread);
    });
  });

  group('the sections', () {
    test('what waits for the person first, then A to Z, and by id where two '
        'have one name', () {
      ShelfInstalled plain(String id, String name) =>
          installedOf(id, name: name, from: 'a');
      final rows = installedRowsOf(
        shelfOf(
          installed: [
            plain('b2', 'Same'),
            plain('b1', 'same'),
            plain('a', 'alpha'),
            installedOf(
              'z',
              name: 'Zulu',
              from: 'a',
              failure: failureOf(
                ExtensionFailureKinds.update,
                CatalogFaultCode.serverError,
                attempts: 2,
              ),
            ),
            installedOf(
              'y',
              name: 'Yankee',
              from: 'a',
              failure: failureOf(
                ExtensionFailureKinds.update,
                CatalogFaultCode.serverError,
              ),
            ),
          ],
          repositories: [repositoryOf('a')],
        ),
      );
      expect(rows.names(HubSectionKind.installed), [
        'Zulu',
        'alpha',
        'same',
        'Same',
        'Yankee',
      ]);
      expect(rows.section(HubSectionKind.installed)!.count, 5);
    });

    test('of the hub: what something is installed from, the others, and the '
        'collections; one without rows not at all', () {
      final rows = rowsOf(
        shelfOf(
          installed: [installedOf('x', from: 'b')],
          repositories: [
            collectionOf('all'),
            repositoryOf('a', items: [itemOf('n', isNew: true)]),
            repositoryOf('b', items: [itemOf('x')]),
          ],
        ),
      );
      expect(
        {for (final one in rows.sections) one.kind: rows.keys(one.kind)},
        {
          HubSectionKind.inUse: [tokenOf('b')],
          HubSectionKind.repositories: [tokenOf('a')],
          HubSectionKind.collections: [tokenOf('all')],
        },
      );
      expect((rows.installed, rows.waiting), (1, 0));
      // The search over them counts as the headings do: without the collection.
      expect((rows.repositories, rows.countedRepositories), (3, 2));
      final none = rowsOf(shelfOf(repositories: [repositoryOf('a')]));
      expect(none.sections.single.kind, HubSectionKind.repositories);
      expect(none.installed, 0);
    });

    test('and how many of them have a newer version, those that are off '
        'left out', () {
      final rows = rowsOf(
        shelfOf(
          installed: [
            installedOf('x', from: 'a', offered: '12'),
            installedOf('y', from: 'a', offered: '12', enabled: false),
            installedOf('z', from: 'a'),
          ],
          repositories: [repositoryOf('a')],
        ),
      );
      expect((rows.installed, rows.waiting, rows.updates), (3, 0, 1));
      expect(rows, isNot(HubRows(sections: rows.sections, installed: 3)));
    });

    test('first how many are installed, then the repositories', () {
      expect(rowsOf(null).isReading, isTrue);
      final steps = HubSteps();
      final first = steps.step(
        shelfOf(installed: [installedOf('x')], repositories: null),
      );
      expect((first.isReading, first.installed), (true, 1));
      expect(first.sections, isEmpty);
      final then = steps.step(
        shelfOf(
          installed: [installedOf('x', from: 'a')],
          repositories: [repositoryOf('a'), repositoryOf('b')],
        ),
      );
      expect(then.isReading, isFalse);
      expect(then.keys(HubSectionKind.inUse), [tokenOf('a')]);
      expect(then.keys(HubSectionKind.repositories), [tokenOf('b')]);
      expect(steps.step(null), same(then));
    });

    test('first run, and nothing installed yet', () {
      final first = rowsOf(shelfOf());
      expect((first.isFirstRun, first.installed), (true, 0));
      expect(first.sections, isEmpty);
      expect(rowsOf(shelfOf(repositories: null)).isFirstRun, isFalse);
      expect(
        rowsOf(shelfOf(installed: [installedOf('x')])).isFirstRun,
        isFalse,
      );
      final nothing = rowsOf(shelfOf(repositories: [repositoryOf('a')]));
      expect((nothing.isFirstRun, nothing.installed), (false, 0));
    });

    test('ten repositories right after the import', () {
      const host = githubFileServer;
      final steps = HubSteps();
      ShelfRepository unread(int i) => repositoryOf(
        'r$i',
        items: null,
        named: false,
        host: host,
        url: 'https://$host/someone/repo$i/main/repo.json',
      );
      final rows = steps.step(
        shelfOf(
          installed: [installedOf('x')],
          repositories: [for (var i = 0; i < 10; i++) unread(i)],
        ),
      );
      expect((rows.isReading, rows.isFirstRun), (false, false));
      final all = rows.section(HubSectionKind.repositories)!;
      expect(all.count, 10);
      expect(
        {for (final row in all.rows) (row as HubRepositoryRow).name.shown},
        hasLength(10),
        reason: 'they can be told apart',
      );
      expect(
        {for (final row in all.rows) (row as HubRepositoryRow).state},
        {HubListState.unread},
      );
      expect(rows.installed, 1);

      // A list that is read fills its own row.
      final then = steps.step(
        shelfOf(
          installed: [installedOf('x')],
          repositories: [
            for (var i = 0; i < 10; i++)
              i == 3 ? repositoryOf('r3', items: [itemOf('y')]) : unread(i),
          ],
        ),
      );
      final now = then.section(HubSectionKind.repositories)!;
      for (var i = 0; i < 10; i++) {
        expect(identical(now.rows[i], all.rows[i]), i != 3, reason: '$i');
      }
      expect(then.repository('r3').name.shown, 'r3');
    });
  });

  group('whatever a stranger writes', () {
    // Eleven code units, one character.
    const family = '👨‍👩‍👧‍👦';
    final names = [
      'n' * 200,
      'شبكة الأفلام',
      '$family$family',
      '\u202Eabc',
      '',
      'a\nb',
    ];

    test('is given on whole, and names no row', () {
      for (final name in names) {
        final shelf = shelfOf(
          installed: [installedOf('x', name: name, from: 'a')],
          repositories: [
            repositoryOf('a', title: name, host: '${'h' * 200}.test'),
          ],
        );
        final row = installedRowsOf(shelf).extension('x');
        expect(row.item.name, name);
        expect(row.key, matches(RegExp(r'^[0-9a-f]{16}$')));
        expect(rowsOf(shelf).repository('a').name.name, name);
      }
    });

    test('is in no toString, and neither is an address', () {
      const name = 'Zq Films';
      final facts = HubFacts(
        work: {
          idOf('x'): HubWorkFailed(
            action: HubAction.install,
            fault: _down,
            had: '1',
          ),
        },
        checks: checksOf('site.test', HostCheckState.blocked, met: {'x'}),
      );
      final shelf = shelfOf(
        installed: [
          installedOf('x', name: name, from: 'a'),
          installedOf('off', name: name, enabled: false),
        ],
        repositories: [
          repositoryOf('a', title: name, fault: _down),
          repositoryOf('b', named: false),
        ],
      );
      final all = [
        rowsOf(shelf, facts: facts),
        installedRowsOf(shelf, facts: facts),
      ];
      final texts = [
        '$all',
        '$facts',
        for (final section in all.expand((rows) => rows.sections)) ...[
          '$section',
          for (final row in section.rows) ...[
            '$row',
            '${row.control}',
            if (row is HubExtensionRow) '${row.note} ${row.source}',
            if (row is HubRepositoryRow) '${row.name} ${row.site}',
          ],
        ],
      ];
      for (final text in texts) {
        expect(text, isNot(contains('k3y7q2m9x')));
        expect(text, isNot(contains('://')));
        expect(text, isNot(contains('Zq')));
        expect(text, isNot(contains('.test')));
      }
    });
  });

  test('two that say the same are equal', () {
    final shelf = shelfOf(
      installed: [
        installedOf('x', from: 'a', authors: ['Mira']),
      ],
      repositories: [
        repositoryOf('a', fault: _down),
        collectionOf('all'),
      ],
    );
    for (final made in [() => rowsOf(shelf), () => installedRowsOf(shelf)]) {
      final (one, other) = (made(), made());
      expect(one, other);
      expect(one.hashCode, other.hashCode);
      expect(one, isNot(rowsOf(shelfOf())));
    }
    expect(const HubSaid(HubDone.removed), const HubSaid(HubDone.removed));
  });
}
