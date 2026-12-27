// What stands on Stremio's page for what is known (plan 6G-4): the third line of
// an add-on's row, its place in the order, and what a search leaves.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart' show ExtensionIds;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/common/extensions/host_checks.dart'
    show HostCheckState;
import 'package:skystream/features/extensions/domain/fault_way.dart'
    show signInFault;
import 'package:skystream/features/extensions/domain/hub_facts.dart'
    show HubCheck, HubSites;
import 'package:skystream/features/extensions/domain/hub_rows.dart'
    show HubAtSite;
import 'package:skystream/features/extensions/domain/stremio_rows.dart';

import '../support/stremio_stage.dart';
import 'support/hub_shelf.dart' show checksOf, faultOf;

final DateTime _at = DateTime.utc(2026, 12, 24, 20);

StremioAddonRow _row(
  StagedAddon addon, {
  HubSites? sites,
  bool helps = true,
  bool? switchedTo,
  bool isAsked = false,
  bool wantsSignIn = false,
}) => StremioAddonRow.of(
  addon.shelved(0),
  sites: sites ?? HubSites(const {}),
  cinemetaHelps: helps,
  switchedTo: switchedTo,
  isAsked: isAsked,
  wantsSignIn: wantsSignIn,
);

void main() {
  final slow = faultOf(CatalogFaultCode.timeout, host: 'nimbus.test');
  final atSite = faultOf(CatalogFaultCode.needsPerson, host: 'nimbus.test');
  final sites = HubSites(checksOf('nimbus.test', HostCheckState.needsPerson));

  group('the third line says what matters most:', () {
    StagedAddon addon({
      bool on = true,
      bool needsSetup = false,
      CatalogFault? fault,
      DateTime? at,
    }) => StagedAddon(
      'Nimbus',
      on: on,
      needsSetup: needsSetup,
      fault: fault,
      checkedAt: at,
    );

    test('that it is being asked, before anything else', () {
      final row = _row(
        addon(on: false, needsSetup: true, fault: slow, at: _at),
        isAsked: true,
      );
      expect(row.note, const StremioAsked());
      expect(row.isBusy, isTrue);
    });

    test('that it is off, whatever else is with it', () {
      final row = _row(
        addon(on: false, needsSetup: true, fault: atSite, at: _at),
        sites: sites,
      );
      expect(row.note, StremioOff(last: StremioNoAnswer(atSite, at: _at)));
    });

    test('that it needs setup, before a fault', () {
      final row = _row(addon(needsSetup: true, fault: slow, at: _at));
      expect(row.note, const StremioNeedsSetup());
    });

    test("its site's check, before what the last check of it said", () {
      final row = _row(
        addon(fault: atSite, at: _at),
        sites: sites,
      );
      expect(row.note, isA<StremioAtSite>());
      final HubAtSite at = (row.note! as StremioAtSite).at;
      expect((at.host, at.state), ('nimbus.test', HostCheckState.needsPerson));
    });

    test('the check that its own calls met since, as long as somebody can pass '
        'it', () {
      StremioNote? met(HostCheckState state, {bool on = true}) => _row(
        addon(on: on, at: _at),
        sites: HubSites({
          'nimbus.test': HubCheck(
            host: 'nimbus.test',
            state: state,
            extensions: {ExtensionIds.stremio(addon().url)},
          ),
        }),
      ).note;
      for (final state in [
        HostCheckState.needsPerson,
        HostCheckState.opening,
      ]) {
        expect((met(state)! as StremioAtSite).at.state, state);
      }
      expect(met(HostCheckState.cleared), StremioAnswered(_at));
      expect(met(HostCheckState.blocked), StremioAnswered(_at));
      expect(met(HostCheckState.needsPerson, on: false), isA<StremioOff>());
    });

    test('that it did not answer, why, and when that was', () {
      expect(
        _row(addon(fault: slow, at: _at)).note,
        StremioNoAnswer(slow, at: _at),
      );
      expect(_row(addon(fault: slow)).note, StremioNoAnswer(slow));
    });

    test('that the Wi-Fi wants a sign-in, where it may be why', () {
      StremioNote? now(CatalogFault fault) =>
          _row(addon(fault: fault, at: _at), wantsSignIn: true).note;
      expect(now(slow), StremioNoAnswer(signInFault, at: _at));
      final gone = faultOf(CatalogFaultCode.notFound, host: 'nimbus.test');
      expect(now(gone), StremioNoAnswer(gone, at: _at));
    });

    test('when it answered, and nothing before anybody asked it', () {
      expect(_row(addon(at: _at)).note, StremioAnswered(_at));
      expect(_row(addon()).note, isNull);
    });
  });

  test('Cinemeta that is off still helps, unless the person says no', () {
    const cinemeta = StagedAddon.cinemeta(on: false);
    expect(_row(cinemeta).note, const StremioOff(helps: true));
    expect(_row(cinemeta, helps: false).note, const StremioOff());
    // Another that says it is Cinemeta isn't.
    const copy = StagedAddon('Cinemeta', on: false, id: 'org.test.cinemeta');
    expect(_row(copy).note, const StremioOff());
  });

  test('what was just switched is shown before the store says it', () {
    final row = _row(const StagedAddon('Nimbus'), switchedTo: false);
    expect((row.isOn, row.note), (false, const StremioOff()));
  });

  test('one whose manifest was never read is called by its host', () {
    final row = _row(const StagedAddon('Nimbus', isRead: false));
    expect((row.name, row.item), ('nimbus.test', null));
    expect((row.needsSetup, row.isConfigurable), (false, false));
  });

  group('the order', () {
    final three = [
      for (final name in ['One', 'Two', 'Three']) _row(StagedAddon(name)),
    ];

    test('counts those that are there, from 1', () {
      final rows = StremioRows(
        addons: [three[0], three[1].gone(), three[2]],
        isReading: false,
      );
      expect(rows.count, 2);
      expect(rows.placeOf(three[0].token), (place: 1, of: 2));
      expect(rows.placeOf(three[1].token), isNull);
      expect(rows.placeOf(three[2].token), (place: 2, of: 2));
      expect(rows.placeOf('nobody'), isNull);
    });

    test('one goes to another place among those that are there, and what went '
        'keeps its line', () {
      final four = [
        three[0],
        three[1].gone(),
        three[2],
        _row(const StagedAddon('Four')),
      ];
      final rows = StremioRows(addons: four, isReading: false);
      List<String> after(int at, int place) => [
        for (final one in rows.withAt(four[at].token, place).addons) one.name,
      ];
      expect(after(0, 2), ['Three', 'Two', 'One', 'Four']);
      expect(after(0, 3), ['Three', 'Two', 'Four', 'One']);
      expect(after(3, 1), ['Four', 'Two', 'One', 'Three']);
      expect(after(2, 9), ['One', 'Two', 'Four', 'Three']);
      expect(rows.withAt(four[0].token, 1), same(rows));
      expect(rows.withAt(four[1].token, 1), same(rows), reason: 'it went');
      expect(rows.withAt('nobody', 1), same(rows));
    });

    test('one that went keeps its place, and what it was', () {
      final gone = three[1].gone();
      expect((gone.isGone, gone.note), (true, const StremioRemoved()));
      expect((gone.key, gone.name), (three[1].key, 'Two'));
    });
  });

  test(
    'a search leaves the add-ons in their order, and Discover in its own',
    () {
      final directory = directoryOf(const [
        StagedAddon('Reef'),
        StagedAddon('Slate'),
      ]);
      final mine = [
        for (final name in ['One', 'Two', 'Three']) _row(StagedAddon(name)),
      ];
      final rows = StremioRows(
        addons: mine,
        isReading: false,
        directory: directory,
        entries: directory.addons,
        finds: StremioFinds(
          query: 't',
          addons: {mine[2].token, mine[1].token},
          entries: [directory.addons.last],
        ),
      );
      expect([for (final one in rows.shownAddons) one.name], ['Two', 'Three']);
      expect(rows.shownEntries.single.item.name, 'Slate');
      for (final (tab, isSearched, count) in [
        (StremioTab.addons, true, 2),
        (StremioTab.addons, false, 3),
        (StremioTab.discover, true, 1),
      ]) {
        expect(rows.foundNothingIn(tab), isFalse);
        expect(rows.countIn(tab, isSearched: isSearched), count);
      }
    },
  );

  test('Discover counts what can still be added', () {
    final directory = directoryOf(const [
      StagedAddon('Reef'),
      StagedAddon('Slate'),
    ]);
    final rows = StremioRows(
      isReading: false,
      directory: directory,
      entries: directory.addons,
      added: {directory.addons.first.item.token: 'its own'},
    );
    expect(rows.offered, 1);
    expect(rows.countIn(StremioTab.discover, isSearched: true), 1);
    expect(rows.searchableIn(StremioTab.discover), 1);
    // A search that finds both of them: the one that was added stays in the
    // list, and is not counted.
    final found = StremioRows(
      isReading: false,
      directory: directory,
      entries: directory.addons,
      added: rows.added,
      finds: StremioFinds(
        query: 'e',
        addons: const {},
        entries: directory.addons,
      ),
    );
    expect(found.shownEntries, hasLength(2));
    expect(found.countIn(StremioTab.discover, isSearched: true), 1);
    // Nobody has looked yet: no number, and not 0.
    for (final rows in [
      const StremioRows(),
      StremioRows(isReading: false, entries: directory.addons),
    ]) {
      expect(rows.countIn(StremioTab.discover, isSearched: true), isNull);
    }
  });

  // The two are named after different things: the address, and the id made of it.
  test("an entry that is there is found by its own name, not by the row's", () {
    const own = StagedAddon('Reef', at: 'https://reef.test/other/x.json');
    final entry = directoryOf(const [StagedAddon('Reef')]).addons.single;
    final rows = StremioRows(
      addons: [_row(own)],
      isReading: false,
      entries: [entry],
      added: {entry.item.token: own.token},
    );
    expect(rows.addon(entry.item.token), isNull);
    expect(rows.addonOfEntry(entry.item.token)?.token, own.token);
    expect(rows.addonOfEntry(own.token), isNull);
    expect(
      const StremioRows(added: {'entry': 'own'}).addonOfEntry('entry'),
      isNull,
      reason: 'its row is still to come',
    );
  });

  test(
    'one that is off says "Off", and keeps how it answered for its detail',
    () {
      expect(
        _row(StagedAddon('Nimbus', on: false, checkedAt: _at, fault: slow))
            .note,
        StremioOff(last: StremioNoAnswer(slow, at: _at)),
      );
      expect(
        _row(StagedAddon('Nimbus', on: false, checkedAt: _at)).note,
        StremioOff(last: StremioAnswered(_at)),
      );
    },
  );

  group('the kinds that narrow Discover', () {
    List<StremioCommunityAddon> of(List<List<String>> types) => directoryOf([
      for (final (at, one) in types.indexed)
        StagedAddon('Reef $at', types: one),
    ]).addons;

    test(
      'are those that some bring and others do not, the commonest first',
      () {
        expect(
          stremioKindsOf(
            of([
              for (var i = 0; i < 6; i++) ['movie', 'series', 'other'],
              for (var i = 0; i < 4; i++) ['movies', 'other'],
              // On Stremio "tv" is channels, and one word for "TV" too.
              for (var i = 0; i < 3; i++) ['tv', 'TV', 'other'],
              // Only one brings it.
              ['events', 'other'],
              for (var i = 0; i < 5; i++) ['Porn', 'other'],
            ]),
          ),
          ['movie', 'series', 'tv'],
        );
      },
    );

    test('are none where a person sees them all at a glance', () {
      final few = [
        for (var i = 0; i < 5; i++) ...[
          ['movie'],
          ['series'],
        ],
      ];
      expect(stremioKindsOf(of(few)), isEmpty);
      expect(
        stremioKindsOf(
          of([
            ...few,
            ['movie'],
          ]),
        ),
        ['movie', 'series'],
      );
    });
  });

  // Its address can hold a key (6G-R8), and what a value says goes into logs.
  test('nothing says an address', () {
    final row = _row(const StagedAddon('Nimbus'));
    final directory = directoryOf(const [StagedAddon('Reef')]);
    for (final value in [
      row,
      StremioRows(addons: [row], entries: directory.addons),
      StremioFinds(query: 'x', addons: {row.token}, entries: directory.addons),
      row.key,
      stremioEntryKey(directory.addons.single),
    ]) {
      expect(
        '$value'.contains(StagedAddon.key),
        isFalse,
        reason: 'what a ${value.runtimeType} says',
      );
    }
  });
}
