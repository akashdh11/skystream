// What CloudStream's hub says and offers where it differs from SkyStream's
// (plan 6D-6): an extension's own window on its row and in its detail, the
// version that waits while CloudStream is off, what an extension brings, and who
// added a repository. What both have in common is `hub_rows_test`'s and
// `hub_detail_test`'s. Everything here is made up.
import 'dart:io' show Directory, File;

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId;
import 'package:sky_data/sky_data.dart' show ExtensionFailureKinds;
import 'package:sky_extensions/sky_extensions.dart'
    show CatalogFault, CatalogFaultCode, ShelfInstalled, ShelfView;
import 'package:skystream/common/extensions/extension_windows.dart';
import 'package:skystream/features/extensions/domain/hub_detail.dart';
import 'package:skystream/features/extensions/domain/hub_facts.dart';
import 'package:skystream/features/extensions/domain/hub_rows.dart';
import 'package:skystream/features/extensions/domain/hub_search.dart';
import 'package:skystream/features/extensions/domain/hub_system.dart';

import '../support/cloudstream_hub.dart'
    show cloudIdOf, cloudStreamed, cloudTokenOf;
import 'support/hub_shelf.dart';

final ExtensionId _x = cloudIdOf('x');
const _settings = ExtensionWindowKind.settings;
const _messages = ExtensionWindowKind.messages;
final CatalogFault _slow = faultOf(CatalogFaultCode.timeout);

/// One repository, `one`, that lists `x`, which is installed unless [one] is
/// null and [isThere] false.
ShelfView _shelf({ShelfInstalled? one, bool isThere = true}) => cloudStreamed(
  shelfOf(
    installed: [if (isThere) one ?? installedOf('x', from: 'one')],
    repositories: [
      repositoryOf('one', items: [itemOf('x')]),
    ],
  ),
);

/// What the page of all that is installed shows.
HubRows _rows(ShelfView shelf, HubFacts facts) => hubInstalledOf(
  system: HubSystem.cloudstream,
  shelf: shelf,
  facts: facts,
).rows;

HubExtensionRow _row(HubFacts facts, {ShelfInstalled? one}) =>
    _rows(_shelf(one: one), facts).cloud('x');

/// The facts of a CloudStream that runs, with a window for the settings of `x`
/// and [window] as what stands with it.
HubFacts _at(
  ExtensionWindow? window, {
  Map<ExtensionId, HubWork> work = const {},
}) => HubFacts(settings: {_x: true}, windows: {_x: ?window}, work: work);

HubDetail _detail(
  HubFacts facts, {
  ShelfInstalled? one,
  bool isAsking = false,
  HubDetail? before,
  HubSystem system = HubSystem.cloudstream,
}) {
  final shelf = _shelf(one: one);
  return hubDetailOf(
    _rows(shelf, facts).cloud('x'),
    system: system,
    shelf: shelf,
    facts: facts,
    isAsking: isAsking,
    before: before,
  );
}

extension on HubRows {
  /// The row of the extension [name] of the repository `one`.
  HubExtensionRow cloud(String name) => [
    for (final section in sections)
      for (final row in section.rows)
        if (row.key == cloudTokenOf(name)) row as HubExtensionRow,
  ].single;
}

HubAct? _act(HubDetail detail, HubActKind kind) =>
    detail.own.where((act) => act.kind == kind).firstOrNull;

void main() {
  group("an extension's window on its row", () {
    test('its settings are known: a gear', () {
      final row = _row(_at(null));
      expect((row.note, row.control), (null, const HubSettings()));
    });

    test('opening: Cancel, for its settings and for its messages', () {
      for (final kind in ExtensionWindowKind.values) {
        final window = ExtensionWindowOpening(kind);
        final row = _row(_at(window));
        expect(row.note, HubAtWindow(window));
        expect(row.control, const HubCancel());
      }
    });

    test('open, or closed with nothing done: as before', () {
      for (final window in const [
        ExtensionWindowOpen(_settings),
        ExtensionWindowNone(ended: ExtensionWindowEnd.cancelled),
      ]) {
        final row = _row(_at(window));
        expect((row.note, row.control), (null, const HubSettings()));
      }
    });

    test('applying is work; applied and every failure keep the gear', () {
      const applying = ExtensionWindowApplying(ExtensionWindowEnd.closed);
      final row = _row(_at(applying));
      expect(
        (row.note, row.control),
        (const HubAtWindow(applying), const HubBusy()),
      );
      for (final window in [
        const ExtensionWindowApplied(ExtensionWindowEnd.closed),
        const ExtensionWindowFailed(ExtensionWindowProblem.noWindow),
        const ExtensionWindowFailed(ExtensionWindowProblem.noMessages),
        const ExtensionWindowFailed(ExtensionWindowProblem.stopped),
        ExtensionWindowFailed(ExtensionWindowProblem.notOpened, fault: _slow),
        ExtensionWindowFailed(ExtensionWindowProblem.notApplied, fault: _slow),
      ]) {
        final row = _row(_at(window));
        expect(row.note, HubAtWindow(window));
        expect(row.control, const HubSettings(), reason: '$window');
      }
    });

    test('one that went while its window opened says why by its own state', () {
      final row = _row(
        _at(const ExtensionWindowFailed(ExtensionWindowProblem.notOpened)),
      );
      expect(row.note, isNull);
      final off = _row(
        _at(
          ExtensionWindowFailed(ExtensionWindowProblem.notOpened, fault: _slow),
        ),
        one: installedOf('x', from: 'one', enabled: false),
      );
      expect(off.note, isNot(isA<HubAtWindow>()));
    });

    test('work that was begun since comes before it', () {
      final row = _row(
        _at(
          const ExtensionWindowApplied(ExtensionWindowEnd.closed),
          work: {_x: const HubWorkRuns(action: HubAction.update)},
        ),
      );
      expect(row.note, isA<HubWorking>());
      expect(row.control, const HubBusy());
    });
  });

  group('while CloudStream is off', () {
    final newer = installedOf('x', from: 'one', version: '12', offered: '13');

    test('a newer version waits for it, and offers nothing by itself', () {
      final on = _row(const HubFacts(), one: newer);
      expect(
        (on.note, on.control),
        (const HubNewer('13'), HubUpdate('13', from: tokenOf('one'))),
      );
      final off = _row(const HubFacts(isOff: true), one: newer);
      expect(
        (off.note, off.control),
        (const HubNewer('13', isPaused: true), const HubNoControl()),
      );
    });
  });

  group('a detail', () {
    test('has Settings only where there is a window', () {
      expect(_act(_detail(_at(null)), HubActKind.settings), isNotNull);
      expect(_act(_detail(const HubFacts()), HubActKind.settings), isNull);
      expect(
        _act(_detail(HubFacts(settings: {_x: false})), HubActKind.settings),
        isNull,
      );
    });

    test('shows it while the extension is asked, and dims it until the detail '
        'closes when there is nothing to set', () {
      const nobodyKnows = HubFacts();
      final asked = _detail(nobodyKnows, isAsking: true);
      final settings = _act(asked, HubActKind.settings)!;
      expect(settings.nothing, isNull);

      final none = HubFacts(settings: {_x: false});
      final told = _detail(none, before: asked);
      expect(_act(told, HubActKind.settings)!.nothing, HubNothing.none);
      expect(
        [for (final act in told.own) act.kind],
        [for (final act in asked.own) act.kind],
        reason: 'nothing moves under the finger',
      );
      // The next opening.
      expect(_act(_detail(none), HubActKind.settings), isNull);
    });

    test('gives an opening up by the button that began it', () {
      final facts = HubFacts(
        settings: {_x: true},
        messages: {_x: 2},
        windows: {_x: const ExtensionWindowOpening(_messages)},
      );
      final detail = _detail(facts);
      expect(_act(detail, HubActKind.support)!.isCancel, isTrue);
      expect(_act(detail, HubActKind.settings)!.isCancel, isFalse);
      expect(
        _act(
          _detail(_at(const ExtensionWindowOpening(_settings))),
          HubActKind.settings,
        )!.isCancel,
        isTrue,
      );
    });

    test('has Support with how many there are, and none for none', () {
      HubAct? support(int count, {bool isOff = false}) => _act(
        _detail(HubFacts(messages: {if (count > 0) _x: count}, isOff: isOff)),
        HubActKind.support,
      );
      expect(support(3)!.count, 3);
      expect(support(0), isNull);
      expect(support(3, isOff: true), isNull);
    });

    test('has the last link by its host alone', () {
      final link = _act(
        _detail(HubFacts(links: {_x: 'help.test'})),
        HubActKind.link,
      );
      expect(link!.host, 'help.test');
    });

    test('after a safe start offers neither a window nor messages', () {
      final detail = _detail(
        HubFacts(settings: {_x: true}, messages: {_x: 1}, safeStart: true),
      );
      expect(_act(detail, HubActKind.settings), isNull);
      expect(_act(detail, HubActKind.support), isNull);
    });

    test('of one that is off by itself keeps the place of Settings, which may '
        'be there once it is on', () {
      final own = installedOf('x', from: 'one', enabled: false);
      final off = _detail(const HubFacts(), one: own);
      expect(_act(off, HubActKind.settings)!.nothing, HubNothing.off);
      final on = _detail(const HubFacts(), isAsking: true, before: off);
      expect(_act(on, HubActKind.settings)!.nothing, isNull);
      expect(on.stops, off.stops, reason: 'the switch stays where it is');
      expect(
        _act(
          _detail(HubFacts(settings: {_x: false}), one: own),
          HubActKind.settings,
        ),
        isNull,
        reason: 'there are none, as was said while it was on',
      );
    });

    test("SkyStream's has Settings until somebody knows there is nothing", () {
      final detail = _detail(const HubFacts(), system: HubSystem.skystream);
      expect(_act(detail, HubActKind.settings), isNotNull);
      expect(_act(detail, HubActKind.support), isNull);
    });
  });

  test('a row knows what its extension brings, and a repository who added '
      'it', () {
    const contents = ExtensionContents(providers: ['Alpha', 'Beta']);
    final facts = HubFacts(
      contents: {_x: contents},
      addedBy: {tokenOf('one'): _x.id},
    );
    expect(_rows(_shelf(), facts).cloud('x').brings, contents);
    final hub = hubRowsOf(
      system: HubSystem.cloudstream,
      shelf: _shelf(),
      facts: facts,
    );
    expect(hub.repository('one').addedBy, 'x');
  });

  test('a search finds an extension by the names of its providers, after what '
      'is called so itself', () async {
    final shelf = cloudStreamed(
      shelfOf(
        installed: [
          installedOf('x', name: 'Harbour', from: 'one'),
          installedOf('y', name: 'Alpha', from: 'one'),
          installedOf('z', name: 'Zebra', from: 'one'),
        ],
        repositories: [repositoryOf('one')],
      ),
    );
    final found = await HubSearcher().find(
      shelf,
      'alpha',
      also: {_x: 'beta\nalpha tv'},
    );
    final rows = hubRowsOf(
      system: HubSystem.cloudstream,
      shelf: shelf,
      facts: const HubFacts(),
      found: found,
    );
    expect(rows.names(HubSectionKind.installed), ['Alpha', 'Harbour']);
  });

  test('a failed load is quoted by a SkyStream row and not by a CloudStream '
      'one, whose words nobody can clean', () {
    // The row has them all the same: the detail quotes them (`HubSystem.quotes`).
    final row = _row(
      const HubFacts(),
      one: installedOf(
        'x',
        from: 'one',
        failure: failureOf(
          ExtensionFailureKinds.load,
          CatalogFaultCode.loadFailed,
          words: 'no main',
        ),
      ),
    );
    expect(
      row.note,
      isA<HubNotLoading>().having((note) => note.words, 'words', 'no main'),
    );
    expect(HubSystem.cloudstream.quotes, isFalse);
    expect(HubSystem.skystream.quotes, isTrue);
  });

  test('no widget and no row asks which system it is: what differs is a field '
      'of HubSystem or a text of HubTexts', () {
    final asks = RegExp(
      r'(==|!=|case)\s*ExtensionSystem\.\w+|ExtensionSystem\.\w+\s*(=>|\|\|)',
    );
    final files = [
      File('lib/features/extensions/domain/hub_rows.dart'),
      File('lib/features/extensions/domain/hub_detail.dart'),
      File('lib/features/extensions/domain/hub_search.dart'),
      for (final file in Directory(
        'lib/features/extensions/presentation',
      ).listSync().whereType<File>())
        if (file.path.split('/').last case final name
            when _hubPages.any(name.startsWith) && name != 'hub_texts.dart')
          file,
    ];
    expect(files.length, greaterThan(12));
    for (final file in files) {
      expect(
        asks.allMatches(file.readAsStringSync()).map((match) => match[0]),
        isEmpty,
        reason: file.path,
      );
    }
  });
}

/// How the files of the hub's own pages begin.
const _hubPages = [
  'hub_',
  'extension_detail',
  'extension_menu',
  'repository_',
  'collection_',
  'add_repository_form',
  'added_text',
  'left_settings',
];
