// What an extension's detail offers in each state, and in which order (plan
// 6C-7): what the state asks for first, then the plan's order; what stands still
// while something is under way; and which stop takes the focus of one that went.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart' show ExtensionFailureKinds;
import 'package:sky_extensions/sky_extensions.dart'
    show CatalogFaultCode, ShelfInstalled, ShelfRepository, ShelfView;
import 'package:skystream/common/extensions/host_checks.dart'
    show HostCheckState;
import 'package:skystream/features/extensions/domain/fault_way.dart'
    show githubFileServer;
import 'package:skystream/features/extensions/domain/hub_detail.dart';
import 'package:skystream/features/extensions/domain/hub_facts.dart';
import 'package:skystream/features/extensions/domain/hub_rows.dart';
import 'package:skystream/features/extensions/domain/hub_search.dart';
import 'package:skystream/features/extensions/domain/hub_system.dart';
import 'package:skystream/features/extensions/domain/hub_visit.dart';

import 'support/hub_shelf.dart';

const _fetch = 'raw.githubusercontent.com';

/// SkyStream's hub as if no extension had anything to set, so that a list of
/// what is offered says nothing of Settings: those have a group of their own.
final _noSettings = HubSystem(
  system: HubSystem.skystream.system,
  noun: HubSystem.skystream.noun,
  copies: HubSystem.skystream.copies,
);

/// An open detail of `x`, over one visit's steps.
final class _Open {
  _Open(
    ShelfView shelf, {
    HubFacts facts = const HubFacts(),
    this.place,
    HubSystem? system,
  }) : system = system ?? _noSettings {
    step(shelf, facts: facts);
  }

  final HubSystem system;

  final InstalledSteps _steps = InstalledSteps();

  /// The repository whose listing it was opened from.
  final String? place;
  HubDetail? detail;

  HubDetail step(
    ShelfView shelf, {
    HubFacts facts = const HubFacts(),
    bool visitEnds = false,
    bool keepsData = false,
    List<HubKept> kept = const [],
  }) {
    final rows = _steps.step(shelf, facts: facts, visitEnds: visitEnds);
    final last =
        detail?.row ??
        HubExtensionRow(
          key: extensionToken('x'),
          control: const HubNoControl(),
          item: itemOf('x'),
        );
    final from = last.source?.token ?? (place == null ? null : tokenOf(place!));
    return detail = hubDetailOf(
      hubExtensionOf(
        last,
        place: from == null
            ? null
            : HubListing(repository: from, id: idOf('x'), key: last.key),
        system: system,
        shelf: shelf,
        facts: facts,
        rows: rows,
      ),
      system: system,
      shelf: shelf,
      facts: facts,
      gone: rows.goneOf(idOf('x')),
      keepsData: keepsData,
      kept: kept,
      before: detail,
    );
  }
}

ShelfRepository _lists(String name, {String version = '1'}) =>
    repositoryOf(name, items: [itemOf('x', version: version)]);

ShelfView _shelf({
  ShelfInstalled? one,
  List<ShelfRepository> repositories = const [],
}) => shelfOf(installed: [?one], repositories: repositories);

HubFacts _doing(HubWork work) => HubFacts(work: {idOf('x'): work});

/// What a person can do, in its order; `*` is under way, `-` waits.
List<String> _acts(HubDetail detail) => [
  for (final act in detail.own) _said(act),
  if (detail.isInstalled) 'enabled',
  for (final act in detail.others) _said(act),
];

String _said(HubAct act) =>
    '${act.isBusy
        ? '*'
        : act.isOff
        ? '-'
        : ''}'
    '${act.kind == HubActKind.installFrom ? 'from ${act.from!.source.name.shown}' : act.kind.name}';

void main() {
  group('what each state offers, in its order:', () {
    void offers(
      String state, {
      ShelfInstalled? one,
      List<ShelfRepository>? repositories,
      HubFacts facts = const HubFacts(),
      String? place,
      required List<String> acts,
    }) => test(state, () {
      final open = _Open(
        _shelf(one: one, repositories: repositories ?? [_lists('a')]),
        facts: facts,
        place: place,
      );
      expect(_acts(open.detail!), acts);
    });

    offers('not installed', place: 'a', acts: ['install']);
    offers(
      'not installed, and in two more repositories',
      place: 'a',
      repositories: [_lists('b'), _lists('a'), _lists('c')],
      acts: ['install', 'from b', 'from c'],
    );
    offers(
      'its install failed',
      place: 'a',
      facts: _doing(
        HubWorkFailed(
          action: HubAction.install,
          fault: faultOf(CatalogFaultCode.timeout, host: 'a.test'),
          from: tokenOf('a'),
        ),
      ),
      acts: ['again'],
    );
    offers(
      'its install failed at GitHub, which the proxy may go round',
      place: 'a',
      facts: HubFacts(
        offerGithubProxy: true,
        work: {
          idOf('x'): HubWorkFailed(
            action: HubAction.install,
            fault: faultOf(CatalogFaultCode.timeout, host: _fetch),
            from: tokenOf('a'),
          ),
        },
      ),
      acts: ['network', 'again'],
    );
    offers(
      'its install failed in a way that nothing here helps, but the list may be '
      'another by now',
      place: 'a',
      facts: _doing(
        HubWorkFailed(
          action: HubAction.install,
          fault: faultOf(CatalogFaultCode.reservedName),
          from: tokenOf('a'),
        ),
      ),
      acts: ['install'],
    );
    offers(
      'installed and well',
      one: installedOf('x', from: 'a'),
      acts: ['enabled', 'remove'],
    );
    offers(
      'off',
      one: installedOf('x', from: 'a', enabled: false),
      acts: ['enabled', 'remove'],
    );
    offers(
      'a newer version waits',
      one: installedOf('x', from: 'a', offered: '2'),
      repositories: [
        _lists('a', version: '2'),
        _lists('b'),
      ],
      acts: ['update', 'enabled', 'from b', 'remove'],
    );
    offers(
      'its update failed: Retry is that update',
      one: installedOf(
        'x',
        from: 'a',
        offered: '2',
        failure: failureOf(
          ExtensionFailureKinds.update,
          CatalogFaultCode.timeout,
          host: 'a.test',
        ),
      ),
      repositories: [_lists('a', version: '2')],
      acts: ['again', 'enabled', 'remove'],
    );
    offers(
      "a site's check stands before its update",
      one: installedOf(
        'x',
        from: 'a',
        offered: '2',
        failure: failureOf(
          ExtensionFailureKinds.update,
          CatalogFaultCode.needsPerson,
          host: 'a.test',
        ),
      ),
      repositories: [_lists('a', version: '2')],
      facts: HubFacts(checks: checksOf('a.test', HostCheckState.needsPerson)),
      acts: ['verify', 'again', 'enabled', 'remove'],
    );
    offers(
      "it doesn't load, and there is a newer one",
      one: installedOf(
        'x',
        from: 'a',
        offered: '2',
        failure: failureOf(
          ExtensionFailureKinds.load,
          CatalogFaultCode.loadFailed,
        ),
      ),
      repositories: [_lists('a', version: '2')],
      acts: ['again', 'update', 'enabled', 'remove'],
    );
    offers(
      'it hangs: its switch and Remove',
      one: installedOf(
        'x',
        from: 'a',
        failure: failureOf(ExtensionFailureKinds.load, CatalogFaultCode.hung),
      ),
      acts: ['enabled', 'remove'],
    );
    offers(
      'its files are missing',
      one: installedOf('x', from: 'a', filesMissing: true),
      acts: ['again', 'enabled', 'remove'],
    );
    offers(
      'in no repository',
      one: installedOf('x', listedNowhere: true),
      repositories: [repositoryOf('a')],
      acts: ['enabled', 'remove'],
    );
    offers(
      'only another repository lists it: from there by its name alone',
      one: installedOf('x', from: 'b', own: false),
      repositories: [_lists('b')],
      acts: ['enabled', 'from b', 'remove'],
    );
    offers(
      "another repository's copy was opened: it is the one installed",
      one: installedOf('x', from: 'a'),
      repositories: [_lists('a'), _lists('b')],
      place: 'b',
      acts: ['enabled', 'from b', 'remove'],
    );
    offers(
      'a repository that is off lists it',
      one: installedOf('x', from: 'a'),
      repositories: [
        _lists('a'),
        repositoryOf('b', items: [itemOf('x')], enabled: false),
      ],
      acts: ['enabled', 'remove'],
    );
    offers(
      'a safe start: nothing that fetches or runs',
      one: installedOf('x', from: 'a', offered: '2'),
      repositories: [
        _lists('a', version: '2'),
        _lists('b'),
      ],
      facts: const HubFacts(safeStart: true),
      acts: ['enabled', 'remove'],
    );
    offers(
      'a safe start, not installed',
      place: 'a',
      facts: const HubFacts(safeStart: true),
      acts: [],
    );
  });

  group('Retry goes by what failed:', () {
    HubWay? again(HubDetail detail) => [
      for (final act in detail.own)
        if (act.kind == HubActKind.again) act.way,
    ].singleOrNull;

    ShelfInstalled fails(CatalogFaultCode code, {bool own = true}) =>
        installedOf(
          'x',
          from: 'a',
          own: own,
          failure: failureOf(ExtensionFailureKinds.load, code),
        );

    test('one that does not load is loaded, a damaged one is fetched', () {
      final loads = _Open(
        _shelf(
          one: fails(CatalogFaultCode.loadFailed),
          repositories: [_lists('a')],
        ),
      );
      expect(again(loads.detail!)?.again, HubAgain.load);
      final damaged = _Open(
        _shelf(
          one: fails(CatalogFaultCode.badDownload),
          repositories: [_lists('a')],
        ),
      );
      expect(again(damaged.detail!)?.again, HubAgain.install);
      expect(again(damaged.detail!)?.from, tokenOf('a'));
    });

    test("the Wi-Fi's sign-in comes before it, where it may be why", () {
      final open = _Open(
        _shelf(
          one: installedOf(
            'x',
            from: 'a',
            failure: failureOf(
              ExtensionFailureKinds.update,
              CatalogFaultCode.noHost,
            ),
          ),
          repositories: [_lists('a')],
        ),
        facts: const HubFacts(wantsSignIn: true),
      );
      expect([for (final act in open.detail!.own) act.kind].take(2), [
        HubActKind.signIn,
        HubActKind.again,
      ]);
    });

    test('never from another repository: that is an action of its own', () {
      final open = _Open(
        _shelf(
          one: fails(CatalogFaultCode.badDownload, own: false),
          repositories: [_lists('a')],
        ),
      );
      expect(again(open.detail!), isNull);
      expect(_acts(open.detail!), ['enabled', 'from a', 'remove']);
    });

    test('a swap that failed is that swap', () {
      final open = _Open(
        _shelf(
          one: installedOf('x', from: 'a'),
          repositories: [_lists('a'), _lists('b')],
        ),
        facts: _doing(
          HubWorkFailed(
            action: HubAction.install,
            fault: faultOf(CatalogFaultCode.timeout, host: 'b.test'),
            from: tokenOf('b'),
            had: '1',
          ),
        ),
      );
      expect(again(open.detail!)?.from, tokenOf('b'));
    });

    test('a removal that failed is that removal', () {
      final open = _Open(
        _shelf(
          one: installedOf('x', from: 'a'),
          repositories: [_lists('a')],
        ),
        facts: _doing(
          HubWorkFailed(
            action: HubAction.remove,
            fault: faultOf(CatalogFaultCode.unexpected),
            had: '1',
          ),
        ),
      );
      expect(again(open.detail!)?.again, HubAgain.remove);
    });
  });

  group('while something is under way', () {
    final free = _shelf(repositories: [_lists('a'), _lists('b')]);
    final has = _shelf(
      one: installedOf('x', from: 'a'),
      repositories: [_lists('a'), _lists('b')],
    );

    test('the button that was pressed turns, and the others wait where they '
        'stand', () {
      final open = _Open(free, place: 'a');
      expect(_acts(open.detail!), ['install', 'from b']);
      open.step(
        free,
        facts: _doing(
          HubWorkRuns(action: HubAction.install, from: tokenOf('a')),
        ),
      );
      expect(_acts(open.detail!), ['*install', '-from b']);
      expect(open.detail!.isAtWork, isTrue);
    });

    test('done, it turns until the shelf has it: what can be done changes '
        'once', () {
      final open = _Open(free, place: 'a')
        ..step(
          free,
          facts: _doing(
            HubWorkRuns(action: HubAction.install, from: tokenOf('a')),
          ),
        );
      final done = _doing(
        HubWorkDone(
          action: HubAction.install,
          version: '1',
          from: tokenOf('a'),
        ),
      );
      open.step(free, facts: done);
      expect(_acts(open.detail!), ['*install', '-from b']);
      open.step(has, facts: done);
      expect(_acts(open.detail!), ['enabled', 'from b', 'remove']);
      expect(open.detail!.row.note, const HubSaid(HubDone.installed));
    });

    test('a swap turns its own button, and then that is its repository', () {
      final open = _Open(has)
        ..step(
          has,
          facts: _doing(
            HubWorkRuns(action: HubAction.install, from: tokenOf('b')),
          ),
        );
      expect(_acts(open.detail!), ['enabled', '*from b', '-remove']);
      expect(open.detail!.isSwitchOff, isFalse);
      open.step(
        _shelf(
          one: installedOf('x', from: 'b'),
          repositories: [_lists('a'), _lists('b')],
        ),
      );
      expect(_acts(open.detail!), ['enabled', 'from a', 'remove']);
      expect(open.detail!.updatesFrom?.token, tokenOf('b'));
    });

    test('a removal turns Remove, and holds the switch', () {
      const work = HubWorkRuns(action: HubAction.remove);
      final open = _Open(has)..step(has, facts: _doing(work));
      expect(_acts(open.detail!), ['enabled', '-from b', '*remove']);
      expect(open.detail!.isSwitchOff, isTrue);
      const done = HubWorkDone(action: HubAction.remove);
      open.step(has, facts: _doing(done));
      expect(_acts(open.detail!), ['enabled', '-from b', '*remove']);
      open.step(free, facts: _doing(done));
      expect(_acts(open.detail!), ['install', 'from b']);
      expect(open.detail!.row.note, const HubSaid(HubDone.removed));
    });

    test('Retry of a failed update turns, and is gone when it worked', () {
      final failed = _shelf(
        one: installedOf(
          'x',
          from: 'a',
          offered: '2',
          failure: failureOf(
            ExtensionFailureKinds.update,
            CatalogFaultCode.timeout,
            host: 'a.test',
          ),
        ),
        repositories: [_lists('a', version: '2')],
      );
      final open = _Open(failed);
      open.step(
        failed,
        facts: _doing(
          const HubWorkRuns(action: HubAction.update, version: '2'),
        ),
      );
      expect(_acts(open.detail!), ['*again', 'enabled', '-remove']);
      open.step(
        _shelf(
          one: installedOf('x', from: 'a', version: '2'),
          repositories: [_lists('a', version: '2')],
        ),
        facts: _doing(
          const HubWorkDone(action: HubAction.update, version: '2'),
        ),
      );
      expect(_acts(open.detail!), ['enabled', 'remove']);
    });

    test("a site's check that somebody passes turns Verify", () {
      final waits = _shelf(
        one: installedOf(
          'x',
          from: 'a',
          failure: failureOf(
            ExtensionFailureKinds.update,
            CatalogFaultCode.needsPerson,
            host: 'a.test',
          ),
        ),
        repositories: [_lists('a')],
      );
      HubFacts at(HostCheckState state) =>
          HubFacts(checks: checksOf('a.test', state));
      final open = _Open(waits, facts: at(HostCheckState.needsPerson));
      open.step(waits, facts: at(HostCheckState.opening));
      expect(_acts(open.detail!), ['*verify', '-again', 'enabled', '-remove']);
      // It ends while the detail is open.
      open.step(waits, facts: at(HostCheckState.cleared));
      expect(_acts(open.detail!), ['again', 'enabled', 'remove']);
    });

    test('opened meanwhile, it shows what is under way', () {
      final open = _Open(
        free,
        place: 'a',
        facts: _doing(
          HubWorkRuns(action: HubAction.install, from: tokenOf('a')),
        ),
      );
      expect(_acts(open.detail!), ['*install', '-from b']);
      final removing = _Open(
        has,
        facts: _doing(const HubWorkRuns(action: HubAction.remove)),
      );
      expect(_acts(removing.detail!), ['enabled', '-from b', '*remove']);
    });

    test('a pass that updates it says so too', () {
      final open = _Open(has)
        ..step(
          has,
          facts: HubFacts(
            pass: HubPass(
              run: HubPassRun(
                asker: HubAsker.app,
                items: {idOf('x'): const HubPassItem(version: '2')},
              ),
            ),
          ),
        );
      expect(_acts(open.detail!), ['*update', 'enabled', '-from b', '-remove']);
    });
  });

  // Plan 6C, 6C-13.
  group('settings that are kept for another source', () {
    const here = HubSource(
      token: 'a',
      name: HubName(host: 'a.test'),
    );
    const kept = [
      HubKept(
        token: 'k0',
        name: HubName(host: 'old.test'),
        to: here,
      ),
      HubKept(token: 'k1', to: here),
    ];
    final has = _shelf(
      one: installedOf('x', from: 'a'),
      repositories: [_lists('a'), _lists('b')],
    );

    test('come before the other repositories, while it is installed', () {
      final open = _Open(has)..step(has, kept: kept);
      expect(_acts(open.detail!), [
        'enabled',
        'useKept',
        'useKept',
        'from b',
        'remove',
      ]);
      expect(
        [for (final act in open.detail!.others.take(2)) act.id],
        ['kept.k0', 'kept.k1'],
      );
      expect(open.detail!.others.any((act) => act.isDanger), isTrue);
      expect(open.detail!.others.first.isDanger, isFalse);
      open.step(has);
      expect(_acts(open.detail!), isNot(contains('useKept')));
    });

    test(
      'are not offered where nobody knows whose the copy is that is there',
      () {
        final open = _Open(has)
          ..step(
            has,
            kept: const [
              HubKept(
                token: 'k0',
                name: HubName(host: 'old.test'),
              ),
            ],
          );
        expect(_acts(open.detail!), isNot(contains('useKept')));
      },
    );

    test('are not offered in a safe start, nor once it is removed', () {
      final safe = _Open(has)
        ..step(has, facts: const HubFacts(safeStart: true), kept: kept);
      expect(_acts(safe.detail!), isNot(contains('useKept')));
      final gone = _Open(has)
        ..step(_shelf(repositories: [_lists('a')]), kept: kept);
      expect(_acts(gone.detail!), isNot(contains('useKept')));
    });

    test('are at a place: its host, or the owner and the name on GitHub, and '
        'never the address', () {
      expect(
        HubName.at('https://old.test/made-up/repo.json').shown,
        'old.test',
      );
      expect(
        HubName.at('https://$githubFileServer/some-one/a_repo/main/r.json')
            .shown,
        'some-one/a_repo',
      );
      expect(HubName.at('no address').shown, isNull);
      expect('${kept.first}', 'HubKept(k0)');
    });
  });

  group('after a removal', () {
    const done = HubWorkDone(action: HubAction.remove);
    final has = _shelf(
      one: installedOf('x', from: 'a'),
      repositories: [_lists('a')],
    );
    final gone = _shelf(repositories: [_lists('a')]);

    test('its settings can go, when it left some', () {
      final open = _Open(has)..step(gone, facts: _doing(done));
      expect(_acts(open.detail!), ['install']);
      open.step(gone, facts: _doing(done), keepsData: true);
      expect(_acts(open.detail!), ['install', 'forget']);
      open.step(has, keepsData: true);
      expect(_acts(open.detail!), ['enabled', 'remove']);
    });

    test('it stays open, as one to install, when the visit ends', () {
      final open = _Open(has)
        ..step(gone, facts: _doing(done))
        ..step(gone, facts: _doing(done), visitEnds: true);
      expect(open.detail!.item.name, 'x');
      expect(_acts(open.detail!), ['install']);
    });

    test('the copy of a repository that nobody knows it is from has no way '
        'back: each repository is another one', () {
      final both = [_lists('a'), _lists('b')];
      final open = _Open(
        _shelf(
          one: installedOf('x', from: 'a', own: false),
          repositories: both,
        ),
      )..step(_shelf(repositories: both), facts: _doing(done));
      expect(_acts(open.detail!), ['from a', 'from b']);
      expect(open.detail!.isRemoved, isTrue);
      open.step(_shelf(repositories: both), visitEnds: true);
      expect(_acts(open.detail!), ['from a', 'from b']);
      expect(open.detail!.isRemoved, isTrue, reason: 'it is still open');
    });

    test('it goes back to where it was from, whatever its row names', () {
      final both = [_lists('b'), _lists('a')];
      final from = _shelf(
        one: installedOf('x', from: 'a'),
        repositories: both,
      );
      for (final place in [null, 'a', 'b']) {
        final open = _Open(from, place: place)
          ..step(_shelf(repositories: both), facts: _doing(done));
        expect(_acts(open.detail!), ['install', 'from b'], reason: '$place');
        expect(open.detail!.own.single.from!.source.name.shown, 'a');
      }
    });

    test('nobody else is where it was from, once that is gone', () {
      final open =
          _Open(
              _shelf(
                one: installedOf('x', from: 'a'),
                repositories: [_lists('b'), _lists('a')],
              ),
              place: 'b',
            )
            ..step(_shelf(repositories: [_lists('b')]), facts: _doing(done))
            ..step(_shelf(repositories: [_lists('b')]), visitEnds: true);
      expect(_acts(open.detail!), ['from b']);
    });

    test('it is one that was removed until it is installed again', () {
      final open = _Open(gone, place: 'a');
      expect(open.detail!.isRemoved, isFalse, reason: 'it was never there');
      open.step(has);
      expect(open.detail!.isRemoved, isFalse);
      open.step(gone, facts: _doing(done));
      expect(open.detail!.isRemoved, isTrue);
      open.step(has);
      expect(open.detail!.isRemoved, isFalse);
    });

    test('one that no repository lists says that it is gone', () {
      final open = _Open(_shelf(one: installedOf('x', listedNowhere: true)))
        ..step(_shelf(), facts: _doing(done));
      expect(open.detail!.row.note, const HubSaid(HubDone.removed));
      expect(_acts(open.detail!), isEmpty);
      open.step(_shelf(), visitEnds: true);
      expect(open.detail!.row.note, const HubSaid(HubDone.removed));
    });
  });

  test('its facts: where its updates come from, and who else lists it', () {
    final detail = _Open(
      _shelf(
        one: installedOf('x', from: 'a', offered: '2'),
        repositories: [
          _lists('a', version: '2'),
          _lists('b', version: '3'),
          repositoryOf('c'),
        ],
      ),
    ).detail!;
    expect(detail.updatesFrom?.name.shown, 'a');
    expect(
      [
        for (final copy in detail.alsoIn)
          (copy.source.name.shown, copy.version),
      ],
      [('b', '3')],
    );
    expect(detail.offered, '2');
    expect(detail.enabled, isTrue);
  });

  test('what says the same is the same object', () {
    final shelf = _shelf(
      one: installedOf('x', from: 'a'),
      repositories: [_lists('a')],
    );
    final open = _Open(shelf);
    final first = open.detail;
    expect(open.step(shelf), same(first));
  });

  test('no address and no key is in what it says of itself', () {
    final detail = _Open(
      _shelf(
        one: installedOf('x', from: 'a'),
        repositories: [_lists('a'), _lists('b')],
      ),
    ).detail!;
    for (final said in [
      '$detail',
      '${detail.others}',
      '${detail.alsoIn}',
      ...detail.stops,
    ]) {
      expect(said, isNot(anyOf(contains('k3y7q2m9x'), contains('https'))));
    }
  });

  group('its own settings', () {
    HubDetail of(
      bool? hasSettings, {
      ShelfInstalled? one,
      bool safeStart = false,
      HubWork? work,
    }) => _Open(
      _shelf(
        one: one ?? installedOf('x', from: 'a', offered: '2'),
        repositories: [
          _lists('a', version: '2'),
          _lists('b'),
        ],
      ),
      system: HubSystem.skystream,
      facts: HubFacts(
        safeStart: safeStart,
        settings: {idOf('x'): ?hasSettings},
        work: {idOf('x'): ?work},
      ),
    ).detail!;

    test('stand after what its state asks for, and before the switch', () {
      expect(_acts(of(true)), [
        'update',
        'settings',
        'enabled',
        'from b',
        'remove',
      ]);
    });

    test('are offered while nobody knows of them, and not where there are '
        'none', () {
      expect(_acts(of(null)), contains('settings'));
      expect(_acts(of(false)), isNot(contains('settings')));
    });

    test('of one that is off, that did not load, and under a safe start', () {
      expect(
        _acts(of(true, one: installedOf('x', from: 'a', enabled: false))),
        contains('settings'),
      );
      expect(
        _acts(
          of(
            null,
            one: installedOf(
              'x',
              from: 'a',
              failure: failureOf(
                ExtensionFailureKinds.load,
                CatalogFaultCode.unexpected,
              ),
            ),
          ),
        ),
        ['again', 'settings', 'enabled', 'from b', 'remove'],
      );
      expect(_acts(of(null, safeStart: true)), [
        'settings',
        'enabled',
        'remove',
      ]);
    });

    test('wait for what is under way', () {
      expect(
        _acts(of(true, work: const HubWorkRuns(action: HubAction.update))),
        contains('-settings'),
      );
    });

    test('are nothing for one that is not installed, and their focus goes to '
        'Install after a removal', () {
      final before = of(true, one: installedOf('x', from: 'a'));
      final now = _Open(
        _shelf(repositories: [_lists('a')]),
        place: 'a',
        system: HubSystem.skystream,
      ).detail!;
      expect(_acts(now), ['install']);
      expect(now.stopAfter('settings', before), 'install');
    });
  });

  group('it starts', () {
    final has = _shelf(
      one: installedOf('x', from: 'a'),
      repositories: [_lists('a')],
    );

    test('on what its state asks for, else on its switch', () {
      final free = _shelf(repositories: [_lists('a')]);
      expect(_Open(free, place: 'a').detail!.startStop, 'install');
      expect(_Open(has).detail!.startStop, 'enabled');
    });

    test('nowhere, when all that can be done takes something away', () {
      final open = _Open(has)
        ..step(
          _shelf(),
          facts: _doing(const HubWorkDone(action: HubAction.remove)),
          keepsData: true,
        );
      expect(_acts(open.detail!), ['forget']);
      expect(open.detail!.startStop, isNull);
    });
  });

  group('the focus of a stop that went goes', () {
    final free = _shelf(repositories: [_lists('a'), _lists('b')]);
    final has = _shelf(
      one: installedOf('x', from: 'a'),
      repositories: [_lists('a'), _lists('b')],
    );

    test('from Install to the switch, never to Remove', () {
      final before = _Open(free, place: 'a').detail!;
      expect(_Open(has).detail!.stopAfter('install', before), 'enabled');
    });

    test('from Remove to Install, which brings it back', () {
      final before = _Open(has).detail!;
      expect(
        _Open(free, place: 'a').detail!.stopAfter('remove', before),
        'install',
      );
    });

    test('from Retry to the switch', () {
      final before = _Open(
        _shelf(
          one: installedOf('x', from: 'a', filesMissing: true),
          repositories: [_lists('a')],
        ),
      ).detail!;
      expect(before.stops, ['close', 'again', 'enabled', 'remove']);
      expect(_Open(has).detail!.stopAfter('again', before), 'enabled');
    });

    test('from the settings that were deleted to what stands before them', () {
      final open = _Open(has)
        ..step(
          free,
          facts: _doing(const HubWorkDone(action: HubAction.remove)),
          keepsData: true,
        );
      final before = open.detail!;
      expect(before.stops.last, 'forget');
      final now = open.step(free);
      expect(now.stopAfter('forget', before), 'from.${tokenOf('b')}');
    });

    test('to Close, when nothing else is left', () {
      final before = _Open(_shelf(one: installedOf('x', listedNowhere: true)))
          .detail!;
      final now = _Open(_shelf()).detail!;
      expect(now.stopAfter('remove', before), 'close');
    });
  });
}
