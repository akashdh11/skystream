// What the detail of an add-on on Stremio's page offers, and when (plan 6G-4),
// and which stop has the focus after one that went.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/common/extensions/host_checks.dart'
    show HostCheckState;
import 'package:skystream/features/extensions/domain/hub_facts.dart';
import 'package:skystream/features/extensions/domain/stremio_detail.dart';
import 'package:skystream/features/extensions/domain/stremio_rows.dart';

import '../support/stremio_stage.dart';
import 'support/hub_shelf.dart' show checksOf, faultOf;

const _nimbus = StagedAddon('Nimbus');
const _orbit = StagedAddon('Orbit');
const _quill = StagedAddon('Quill');

/// The rows of [addons], as the page has them.
StremioRows _rows(
  List<StagedAddon> addons, {
  Map<String, HubCheck> sites = const {},
  String? asked,
  bool wantsSignIn = false,
  List<StagedAddon> found = const [],
  Map<String, String> added = const {},
}) => StremioRows(
  isReading: false,
  addons: [
    for (final (at, one) in addons.indexed)
      StremioAddonRow.of(
        one.shelved(at),
        sites: HubSites(sites),
        cinemetaHelps: true,
        isAsked: asked == one.name,
        wantsSignIn: wantsSignIn,
      ),
  ],
  entries: directoryOf(found).addons,
  added: added,
);

StremioDetail _of(
  StremioRows rows,
  String token, {
  Map<String, HubWork> works = const {},
  bool opensSites = true,
  bool isSafeStart = false,
}) => stremioDetailOf(
  rows,
  works,
  token,
  opensSites: opensSites,
  isSafeStart: isSafeStart,
)!;

String _entry(StagedAddon one) => directoryOf([one]).addons.single.item.token;

List<String> _own(StremioDetail detail) => [
  for (final one in detail.own) one.id,
];
List<String> _others(StremioDetail detail) => [
  for (final one in detail.others) one.id,
];

void main() {
  group("one of the person's", () {
    test('that answers can be moved, checked and removed', () {
      final detail = _of(_rows([_nimbus, _orbit, _quill]), _orbit.token);
      expect(_own(detail), isEmpty);
      expect(_others(detail), ['moveUp', 'moveDown', 'check', 'remove']);
      expect((detail.place, detail.isOn), ((place: 2, of: 3), true));
    });

    test('that is the first or the last goes one way only', () {
      final rows = _rows([_nimbus, _orbit]);
      List<String> off(StagedAddon one) => [
        for (final act in _of(rows, one.token).others)
          if (act.isOff) act.id,
      ];
      expect(off(_nimbus), ['moveUp']);
      expect(off(_orbit), ['moveDown']);
    });

    test('that stands alone has no place, and nowhere to go', () {
      final detail = _of(_rows([_nimbus]), _nimbus.token);
      expect(detail.place, isNull);
      expect(_others(detail), ['check', 'remove']);
    });

    test('is not moved through what a search shows', () {
      final all = _rows([_nimbus, _orbit]);
      final rows = StremioRows(
        addons: all.addons,
        isReading: false,
        finds: StremioFinds(
          query: 'n',
          addons: {_nimbus.token},
          entries: const [],
        ),
      );
      final detail = _of(rows, _nimbus.token);
      expect(detail.place, isNull);
      expect(_others(detail), ['check', 'remove']);
    });

    // Whoever switched it off because it failed can see whether it is back.
    test('that is off can be checked all the same', () {
      final detail = _of(
        _rows([const StagedAddon('Nimbus', on: false)]),
        _nimbus.token,
      );
      expect(detail.isOn, isFalse);
      expect(_own(detail), isEmpty);
      expect(_others(detail), ['check', 'remove']);
    });

    test('that needs setup sends to its website, where there is a browser', () {
      final rows = _rows([const StagedAddon('Nimbus', needsSetup: true)]);
      expect(_own(_of(rows, _nimbus.token)), ['setUp']);
      expect(_others(_of(rows, _nimbus.token)), ['check', 'remove']);
      final onTv = _of(rows, _nimbus.token, opensSites: false);
      expect(_own(onTv), isEmpty);
      expect(onTv.isConfigurable, isTrue);
    });

    test('that can be set up in another way offers it after the rest', () {
      final rows = _rows([const StagedAddon('Nimbus', isConfigurable: true)]);
      expect(_others(_of(rows, _nimbus.token)), [
        'check',
        'configure',
        'remove',
      ]);
      expect(_others(_of(rows, _nimbus.token, opensSites: false)), [
        'check',
        'remove',
      ]);
    });

    test('that did not answer offers Retry first, and no second check', () {
      final detail = _of(
        _rows([
          StagedAddon(
            'Nimbus',
            fault: faultOf(CatalogFaultCode.timeout, host: 'nimbus.test'),
          ),
        ]),
        _nimbus.token,
      );
      expect(
        detail.own.single,
        const StremioAct(StremioActKind.check, isRetry: true),
      );
      expect(_others(detail), ['remove']);
    });

    test("that did not answer offers the Wi-Fi's sign-in first, while it wants "
        'one, and its own check beside it', () {
      final detail = _of(
        _rows([
          StagedAddon(
            'Nimbus',
            fault: faultOf(CatalogFaultCode.timeout, host: 'nimbus.test'),
          ),
        ], wantsSignIn: true),
        _nimbus.token,
      );
      expect(detail.own.single, const StremioAct(StremioActKind.signIn));
      expect(_others(detail), ['check', 'remove']);
    });

    test("at its site's check offers Verify, which waits while it opens", () {
      final addon = StagedAddon(
        'Nimbus',
        fault: faultOf(CatalogFaultCode.needsPerson, host: 'nimbus.test'),
      );
      for (final (state, isBusy) in [
        (HostCheckState.needsPerson, false),
        (HostCheckState.opening, true),
        (HostCheckState.checking, true),
      ]) {
        final detail = _of(
          _rows([addon], sites: checksOf('nimbus.test', state)),
          _nimbus.token,
        );
        expect(
          detail.own.single,
          StremioAct(StremioActKind.verify, isBusy: isBusy),
          reason: state.name,
        );
      }
    });

    test(
      'at a check that nobody can pass now offers Retry, and no second check',
      () {
        final addon = StagedAddon(
          'Nimbus',
          fault: faultOf(CatalogFaultCode.needsPerson, host: 'nimbus.test'),
        );
        for (final state in [
          // No store has a newer browser for this device.
          HostCheckState.outdated,
          HostCheckState.blocked,
          HostCheckState.ineffective,
          HostCheckState.sentElsewhere,
          HostCheckState.unreachable,
        ]) {
          final detail = _of(
            _rows([addon], sites: checksOf('nimbus.test', state)),
            _nimbus.token,
          );
          expect(
            detail.own.single,
            const StremioAct(StremioActKind.check, isRetry: true),
            reason: state.name,
          );
          expect(_others(detail), ['remove'], reason: state.name);
        }
      },
    );

    test('at a check that this browser is too old for offers a newer one, and '
        'its own check beside it', () {
      final addon = StagedAddon(
        'Nimbus',
        fault: faultOf(CatalogFaultCode.needsPerson, host: 'nimbus.test'),
      );
      final detail = _of(
        _rows(
          [addon],
          sites: checksOf(
            'nimbus.test',
            HostCheckState.outdated,
            canUpdate: true,
          ),
        ),
        _nimbus.token,
      );
      expect(detail.own.single, const StremioAct(StremioActKind.browser));
      expect(_others(detail), ['check', 'remove']);
    });

    test('that is being asked shows it on its check', () {
      final detail = _of(_rows([_nimbus], asked: 'Nimbus'), _nimbus.token);
      final [check, remove] = detail.others;
      expect((check.id, check.isBusy), ('check', true));
      expect((remove.id, remove.isBusy), ('remove', false));
    });

    test('that was removed offers itself again, and has no switch', () {
      final rows = StremioRows(
        addons: [
          _rows([_nimbus]).addons.single.gone(),
        ],
        isReading: false,
      );
      final detail = _of(rows, _nimbus.token);
      expect(_own(detail), ['addAgain']);
      expect(_others(detail), isEmpty);
      expect(detail.isOn, isNull);
    });

    test('on a start without extensions can go, and is asked nothing', () {
      final detail = _of(
        _rows([_nimbus, _orbit]),
        _nimbus.token,
        isSafeStart: true,
      );
      expect(detail.stops, ['close', 'enabled', 'moveDown', 'remove']);
    });
  });

  test("Cinemeta has the switch that helps others, by its address or by its "
      "manifest's id, and no other has it", () {
    const copy = StagedAddon('Cinemeta', id: 'com.linvo.cinemeta');
    for (final (one, helps) in [
      (const StagedAddon.cinemeta(), true),
      (copy, true),
      (_nimbus, false),
      (const StagedAddon.openSubtitles(), false),
    ]) {
      expect(_of(_rows([one]), one.token).canHelp, helps, reason: one.name);
    }
  });

  group("one of Discover's", () {
    const reef = StagedAddon('Reef', isConfigurable: true);
    const slate = StagedAddon('Slate', needsSetup: true);
    final rows = _rows(const [], found: [reef, slate]);

    test('can be installed, or set up where it has to be', () {
      final one = _of(rows, _entry(reef));
      expect(_own(one), ['install']);
      expect(_others(one), ['configure']);
      final other = _of(rows, _entry(slate));
      expect(_own(other), ['setUp']);
      expect(_others(other), isEmpty);
      expect(one.isOn, isNull);
    });

    test('on a TV has no button for its website', () {
      expect(_of(rows, _entry(reef), opensSites: false).stops, [
        'close',
        'install',
      ]);
      expect(_of(rows, _entry(slate), opensSites: false).stops, ['close']);
    });

    // To install it once more would put the plain setup in the place of theirs,
    // and forget their address (6G-R9).
    test("that is there already is the person's own, in whatever setup", () {
      const own = StagedAddon('Reef', at: 'https://reef.test/other/x.json');
      for (final mine in [reef, own]) {
        final token = _entry(reef);
        final rows = _rows(
          [_nimbus, mine],
          found: [reef, slate],
          added: {token: mine.token},
        );
        final detail = _of(rows, token);
        expect(detail.token, mine.token, reason: 'its row in the list');
        expect((detail.entry, detail.isOn), (null, true));
        expect(detail.stops, isNot(contains('install')));
        expect(detail.stops, contains('remove'));
      }
    });

    test('that was added a moment ago waits for its row, with no Install to '
        'press', () {
      final token = _entry(reef);
      final rows = _rows([_nimbus], found: [reef], added: {token: reef.token});
      expect(
        _of(rows, token).own.single,
        const StremioAct(StremioActKind.install, isBusy: true),
      );
    });

    test('says that it is being added, and why that failed', () {
      final token = _entry(reef);
      final runs = _of(
        rows,
        token,
        works: {token: const HubWorkRuns(action: HubAction.install)},
      );
      expect(runs.own.single.isBusy, isTrue);
      final failed = HubWorkFailed(
        action: HubAction.install,
        fault: faultOf(CatalogFaultCode.timeout),
      );
      final after = _of(rows, token, works: {token: failed});
      expect(after.failed, failed);
      expect(after.own.single.isBusy, isFalse);
    });
  });

  test('nobody who is nowhere has a detail', () {
    expect(
      stremioDetailOf(
        _rows([_nimbus]),
        const {},
        'nobody',
        opensSites: true,
        isSafeStart: false,
      ),
      isNull,
    );
  });

  group('the focus after a stop that went', () {
    final rows = _rows([_nimbus, _orbit, _quill]);
    StremioDetail at(StagedAddon one, [StremioRows? among]) =>
        _of(among ?? rows, one.token);

    test('is on the other way at either end of the order', () {
      final middle = at(_orbit);
      expect(at(_nimbus).stopAfter('moveUp', middle), 'moveDown');
      expect(at(_quill).stopAfter('moveDown', middle), 'moveUp');
    });

    test('is on what undoes a removal, and on the switch after an add', () {
      final gone = _of(
        StremioRows(addons: [rows.addons.first.gone()], isReading: false),
        _nimbus.token,
      );
      expect(gone.stopAfter('remove', at(_nimbus)), 'addAgain');
      expect(gone.stopAfter('enabled', at(_nimbus)), 'addAgain');
      expect(at(_nimbus).stopAfter('addAgain', gone), 'enabled');
    });

    test('is on what stood after it, else before it', () {
      final other = at(
        _orbit,
        _rows([_nimbus, const StagedAddon('Orbit', isConfigurable: true)]),
      );
      expect(at(_orbit).stopAfter('configure', other), 'remove');
      final alone = at(_nimbus, _rows([_nimbus]));
      expect(alone.stopAfter('moveDown', at(_nimbus)), 'check');
      expect(alone.stopAfter('nowhere', alone), 'close');
    });
  });
}
