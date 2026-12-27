// The chips that narrow a long list of extensions, on a repository's page and on
// the page of all that is installed, and that second page itself: what stands on
// it, what is told there alone, and what a removal leaves (plan 6D, point 5).
// Which chips there are for what a list names is `hub_filter_test`'s. Every
// repository and extension is made up.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_data/sky_data.dart' show ExtensionFailureKinds;
import 'package:sky_extensions/sky_extensions.dart' show CatalogFaultCode;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, press;
import 'package:skystream/features/extensions/extensions.dart';

import '../../../support/app_golden.dart';
import '../domain/support/hub_shelf.dart';
import '../support/hub_pump.dart';
import '../support/hub_remote.dart';
import '../support/repository_world.dart';

final String _one = tokenOf('one');

/// The group of the page of the repository "one".
final String _group = '$hubGroup-$_one';

/// The row of [id] on that page, and on the page of all that is installed.
String _listed(String id) => rowStop(listedKey('one', id), group: _group);
String _installed(String id) =>
    rowStop(extensionToken(id), group: installedGroup);

/// The chip [name], on the page of "one" unless [group] is another's.
String _chip(String name, {String? group}) =>
    '${group ?? _group}.filters.$name';

/// Tall enough that every row of the lists here is built.
const Size _tall = Size(1000, 2400);

List<String> _names(int count) => [
  for (var i = 0; i < count; i++) 'a${'$i'.padLeft(3, '0')}',
];

/// Fourteen extensions, of which some name kinds of titles and languages, and
/// three are installed.
RepositoryWorld _world() =>
    RepositoryWorld(
        {'one': _names(14)},
        installed: {'a001': 'one', 'a005': 'one', 'a008': 'one'},
      )
      ..types = {
        for (final id in ['a000', 'a001', 'a002', 'a003', 'a012'])
          id: ['Movie'],
        'a004': ['Movie', 'TvSeries'],
        for (final id in ['a005', 'a006']) id: ['TvSeries'],
        'a007': ['AsianDrama'],
      }
      ..languages = {
        for (final id in ['a000', 'a001']) id: ['en'],
        for (final id in ['a004', 'a005', 'a006']) id: ['de'],
      }
      ..tell();

Future<void> _settle(WidgetTester tester) async {
  // Not `pumpAndSettle`: a spinner never settles.
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Opens the page [page] of [world], that of "one" unless it is another, or
/// [onHub] the hub.
Future<HubPanesState> _open(
  WidgetTester tester,
  RepositoryWorld world, {
  String? page,
  bool onHub = false,
  FormFactorPreset preset = FormFactorPreset.desktop,
  Size? size = _tall,
}) async {
  await pumpHub(
    tester,
    world.stage,
    preset: preset,
    size: size,
    page: HubPanes(HubSystem.skystream, page: onHub ? null : page ?? _one),
  );
  await _settle(tester);
  return tester.state<HubPanesState>(find.byType(HubPanes));
}

Future<void> _tap(WidgetTester tester, String stop) async {
  await tester.ensureVisible(hubStop(stop));
  await tester.pump();
  await tester.tap(hubStop(stop));
  await _settle(tester);
}

/// The person leaves the page of all that is installed and opens it again.
Future<void> _again(WidgetTester tester) async {
  final panes = tester.state<HubPanesState>(find.byType(HubPanes))..show(null);
  await _settle(tester);
  panes.show(RepositoryPage.installed);
  await _settle(tester);
}

Future<void> _type(WidgetTester tester, String text, {String? group}) async {
  await typeInSearch(tester, text, group: group ?? _group);
  await _settle(tester);
}

/// What the chips say, those that are on in brackets.
List<String> _chips(WidgetTester tester) => [
  for (final chip in tester.widgetList<NfChip>(find.byType(NfChip)))
    chip.selected ? '[${chip.label}]' : chip.label,
];

/// Which of [ids] have a row on the page, from the top down.
List<String> _shown(
  WidgetTester tester, {
  Iterable<String>? ids,
  String Function(String id) stop = _listed,
}) {
  final at = {
    for (final id in ids ?? _names(14))
      if (hubStop(stop(id)).evaluate().isNotEmpty)
        id: tester.getTopLeft(hubStop(stop(id))).dy,
  };
  return at.keys.toList()..sort((a, b) => at[a]!.compareTo(at[b]!));
}

/// What the open menu offers, the one that is chosen in brackets.
List<String> _offered(WidgetTester tester) => [
  for (final row in tester.widgetList<NfMenuRow>(find.byType(NfMenuRow)))
    row.selected ?? false ? '[${row.label}]' : row.label,
];

/// Presses [row] in the menu of the languages, which it opens.
Future<void> _speak(WidgetTester tester, String row) async {
  await _tap(tester, _chip('language'));
  await tester.tap(
    find.byWidgetPredicate((it) => it is NfMenuRow && it.label == row),
  );
  await _settle(tester);
  expect(find.byType(NfMenuRow), findsNothing);
}

/// Removes the extension whose row is [stop], from its menu.
Future<void> _remove(WidgetTester tester, String stop) async {
  await tester.longPress(hubStop(stop));
  await _settle(tester);
  await tester.tap(find.text('Remove'));
  await _settle(tester);
  await tester.tap(hubStop('confirm.ok'));
  await _settle(tester);
}

void main() {
  setUpAll(loadAppTestFonts);

  group('the chips', () {
    testWidgets('stand over thirteen extensions with the search, and not over '
        'twelve', (tester) async {
      for (final (count, isLong) in [(12, false), (13, true)]) {
        await _open(tester, RepositoryWorld({'one': _names(count)}));
        expect(
          hubStop('$_group.find'),
          isLong ? findsOneWidget : findsNothing,
          reason: '$count',
        );
        expect(_chips(tester), isLong ? ['[All 13]'] : isEmpty);
        expect(_shown(tester), _names(count));
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('are there for what the extensions name, and for what is '
        'installed', (tester) async {
      final world = RepositoryWorld({'one': _names(14)});
      await _open(tester, world);
      Future<void> now(List<String> chips) async {
        world.tell();
        await _settle(tester);
        expect(_chips(tester), chips);
      }

      await now(['[All 14]']);
      world.languages = {
        'a000': ['en'],
        'a001': ['en'],
      };
      await now(['[All 14]']);
      world.languages = {
        'a000': ['en'],
        'a001': ['de'],
      };
      await now(['[All 14]', 'Languages']);
      world.types = {
        'a000': ['TvSeries'],
        'a001': ['Movie'],
        'a002': ['Movie'],
      };
      await now(['[All 14]', 'Movies', 'Series', 'Languages']);
      world.installed['a003'] = 'one';
      await now(['[All 14]', 'Installed 1', 'Movies', 'Series', 'Languages']);
      // One that all of them bring narrows nothing.
      world
        ..types = {
          for (final id in _names(14)) id: ['Movie'],
        }
        ..languages = const {}
        ..installed.clear();
      await now(['[All 14]']);
    });

    testWidgets('a kind narrows the list, and pressed again, or with "All", '
        'everything is back', (tester) async {
      await _open(tester, _world());
      const others = ['Series', 'Asian Drama', 'Languages'];
      expect(_chips(tester), ['[All 14]', 'Installed 3', 'Movies', ...others]);

      for (final back in ['kind-movie', 'all']) {
        await _tap(tester, _chip('kind-movie'));
        expect(_chips(tester), [
          'All 14',
          'Installed 3',
          '[Movies]',
          ...others,
        ]);
        expect(_shown(tester), [
          'a000',
          'a001',
          'a002',
          'a003',
          'a004',
          'a012',
        ]);
        await _tap(tester, _chip(back));
        expect(_shown(tester), _names(14), reason: back);
        expect(_chips(tester).first, '[All 14]', reason: back);
        expect(_chips(tester), contains('Movies'), reason: back);
      }

      // One at a time.
      await _tap(tester, _chip('kind-movie'));
      await _tap(tester, _chip('kind-series'));
      expect(_shown(tester), ['a004', 'a005', 'a006']);
      await _tap(tester, _chip('there'));
      expect(_shown(tester), ['a001', 'a005', 'a008']);
      expect(_chips(tester), ['All 14', '[Installed 3]', 'Movies', ...others]);
    });

    testWidgets('"Installed" and a language go together, and "All" takes both '
        'back', (tester) async {
      await _open(tester, _world());
      await _tap(tester, _chip('there'));
      await _speak(tester, 'German');
      expect(_shown(tester), ['a005']);
      expect(_chips(tester), [
        'All 14',
        '[Installed 3]',
        'Movies',
        'Series',
        'Asian Drama',
        '[Language: German]',
      ]);

      // Each goes by itself.
      await _tap(tester, _chip('there'));
      expect(_shown(tester), ['a004', 'a005', 'a006']);
      await _tap(tester, _chip('there'));
      await _speak(tester, 'All');
      expect(_shown(tester), ['a001', 'a005', 'a008']);
      expect(_chips(tester).last, 'Languages');

      await _speak(tester, 'German');
      await _tap(tester, _chip('all'));
      expect(_shown(tester), _names(14));
      expect(_chips(tester).where((chip) => chip.startsWith('[')), [
        '[All 14]',
      ]);
    });

    testWidgets('the last choice counts where two of them leave nothing', (
      tester,
    ) async {
      await _open(tester, _world());
      await _tap(tester, _chip('kind-asiandrama'));
      expect(_shown(tester), ['a007']);
      await _speak(tester, 'German');
      expect(_shown(tester), ['a004', 'a005', 'a006']);
      expect(
        _chips(tester),
        containsAll(['Asian Drama', '[Language: German]']),
      );
      await _tap(tester, _chip('kind-asiandrama'));
      expect(_shown(tester), ['a007']);
      expect(_chips(tester), containsAll(['[Asian Drama]', 'Languages']));
    });

    testWidgets('the languages open at their chip, "All" first and the chosen '
        'one marked', (tester) async {
      await _open(tester, _world());
      final chip = tester.getRect(
        find.byWidgetPredicate(
          (it) => it is NfChip && it.stopId == _chip('language'),
        ),
      );
      final strip = tester.getRect(hubStop(_chip('all')));
      expect(chip.left, greaterThan(strip.right), reason: 'not the first');

      await _tap(tester, _chip('language'));
      expect(_offered(tester), ['[All]', 'English', 'German']);
      final menu = tester.getRect(find.byType(NfPopoverSurface));
      expect(menu.left, moreOrLessEquals(chip.left, epsilon: 1));
      expect(menu.top, moreOrLessEquals(chip.bottom, epsilon: 1));
      await tester.tapAt(const Offset(4, 4));
      await _settle(tester);
      expect(_shown(tester), _names(14), reason: 'none was chosen');

      await _speak(tester, 'English');
      expect(_shown(tester), ['a000', 'a001']);
      await _tap(tester, _chip('language'));
      expect(_offered(tester), ['All', '[English]', 'German']);
    });

    testWidgets('a language counts that is chosen after a turn has built the '
        'page anew under the menu', (tester) async {
      final panes = await _open(tester, _world());
      await _tap(tester, _chip('language'));
      panes.turn();
      await _settle(tester);
      await tester.tap(
        find.byWidgetPredicate((it) => it is NfMenuRow && it.label == 'German'),
      );
      await _settle(tester);
      expect(tester.takeException(), isNull);
      expect(_shown(tester), ['a004', 'a005', 'a006']);
      expect(_chips(tester).last, '[Language: German]');
    });

    testWidgets('a search and a chip work together, and "no match" offers to '
        'clear both', (tester) async {
      await _open(tester, _world());
      await _type(tester, 'a01');
      expect(_shown(tester), ['a010', 'a011', 'a012', 'a013']);
      await _tap(tester, _chip('kind-movie'));
      expect(_shown(tester), ['a012']);
      expect(hubStop('$_group.clear'), findsNothing);
      await _type(tester, 'a00');
      expect(_shown(tester), ['a000', 'a001', 'a002', 'a003', 'a004']);

      await _type(tester, 'a013');
      expect(_shown(tester), isEmpty);
      expect(find.text('No provider matches “a013”'), findsOneWidget);
      expect(_chips(tester), contains('[Movies]'));
      await _tap(tester, '$_group.clear');
      expect(
        tester.widget<EditableText>(find.byType(EditableText)).controller.text,
        isEmpty,
      );
      expect(_chips(tester), containsAll(['[All 14]', 'Movies']));
      expect(_shown(tester), _names(14));
    });

    testWidgets('one that is removed under "Installed" keeps its row until the '
        'chip is pressed again', (tester) async {
      final world = _world();
      await _open(tester, world);
      await _tap(tester, _chip('there'));
      final at = {
        for (final id in ['a001', 'a005', 'a008'])
          id: tester.getRect(hubStop(_listed(id))),
      };

      await _remove(tester, _listed('a005'));
      expect(world.stage.catalog.uninstalled, [idOf('a005')]);
      expect(_shown(tester), at.keys);
      for (final MapEntry(key: id, value: rect) in at.entries) {
        expect(tester.getRect(hubStop(_listed(id))), rect, reason: id);
      }
      expect(
        rowSays(tester, listedKey('one', 'a005'), group: _group),
        contains('Removed'),
      );
      expect(_chips(tester), contains('[Installed 2]'));

      await _tap(tester, _chip('there'));
      expect(_shown(tester), _names(14));
      await _tap(tester, _chip('there'));
      expect(_shown(tester), ['a001', 'a008']);
    });

    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.desktop,
    ]) {
      testWidgets('an install moves no row, though it is the first and brings '
          'its chip, on a ${preset.name}', (tester) async {
        final world = RepositoryWorld({'one': _names(14)});
        await _open(
          tester,
          world,
          preset: preset,
          size: Size(preset.isDesktopOs ? 1000 : 400, 2400),
        );
        expect(_chips(tester), ['[All 14]']);
        Map<String, Rect> places() => {
          for (final id in _names(14)) id: tester.getRect(hubStop(_listed(id))),
        };
        final before = places();
        world.hold(['a006']);
        await tester.tap(hubStop('${_listed('a006')}.control'));
        await _settle(tester);
        expect(places(), before, reason: 'while it is installed');

        world.release('a006');
        await _settle(tester);
        expect(world.installed, {'a006': 'one'});
        expect(_chips(tester), ['[All 14]', 'Installed 1']);
        expect(places(), before, reason: 'once it is');
        expect(_shown(tester), _names(14));
      });
    }
  });

  group('all that is installed', () {
    /// Of two repositories; "elm" and "cove" wait for the person.
    RepositoryWorld some() =>
        RepositoryWorld(
            {
              'one': ['ash', 'dune', 'elm', 'fern'],
              'two': ['bay', 'cove'],
            },
            installed: {
              for (final id in ['ash', 'dune', 'elm']) id: 'one',
              for (final id in ['bay', 'cove']) id: 'two',
            },
          )
          ..failures = {
            for (final id in ['cove', 'elm'])
              id: failureOf(
                ExtensionFailureKinds.load,
                CatalogFaultCode.timeout,
                attempts: 2,
              ),
          }
          ..tell();

    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.desktop,
      FormFactorPreset.tv,
    ]) {
      testWidgets('is a page with every extension, those that wait for the '
          'person first, and with no buttons, on a ${preset.name}', (
        tester,
      ) async {
        await pumpHub(
          tester,
          some().stage,
          preset: preset,
          page: installedPage(),
        );
        await _settle(tester);
        expect(find.textContaining('All installed'), findsOneWidget);
        expect(
          _shown(
            tester,
            ids: ['ash', 'bay', 'cove', 'dune', 'elm', 'fern'],
            stop: _installed,
          ),
          ['cove', 'elm', 'ash', 'bay', 'dune'],
        );
        for (final id in ['install-all', 'options', 'refresh', 'remove']) {
          expect(hubStop('$installedGroup.$id'), findsNothing, reason: id);
        }
        expect(find.textContaining('Install all'), findsNothing);
      });
    }

    testWidgets('has a search and chips for a long list, and none for what is '
        'installed', (tester) async {
      final ids = _names(13);
      final world = RepositoryWorld(
        {'one': ids},
        installed: {for (final id in ids) id: 'one'},
      );
      await _open(tester, world, page: RepositoryPage.installed);
      expect(hubStop('$installedGroup.find'), findsOneWidget);
      expect(_chips(tester), isEmpty, reason: 'they name nothing');

      // They come with the page and not later, which would push the rows down.
      final at = tester.getRect(hubStop(_installed('a005')));
      world
        ..types = {
          'a003': ['Movie'],
        }
        ..tell();
      await _settle(tester);
      expect(_chips(tester), isEmpty, reason: 'the rows stand');
      expect(tester.getRect(hubStop(_installed('a005'))), at);

      await _again(tester);
      expect(_chips(tester), ['[All 13]', 'Movies']);
      await _tap(tester, _chip('kind-movie', group: installedGroup));
      expect(_shown(tester, stop: _installed), ['a003']);
    });

    testWidgets(
      'gets a search in its header as it grows long while it is open, '
      'and moves no row',
      (tester) async {
        final ids = _names(13);
        final world = RepositoryWorld(
          {'one': ids},
          installed: {for (final id in ids.take(12)) id: 'one'},
        );
        await _open(tester, world, page: RepositoryPage.installed);
        final at = tester.getRect(hubStop(_installed('a005')));
        expect(hubStop('$installedGroup.find'), findsNothing);
        world
          ..installed['a012'] = 'one'
          ..tell();
        await _settle(tester);
        expect(_shown(tester, stop: _installed), ids);
        expect(hubStop('$installedGroup.find'), findsOneWidget);
        expect(tester.getRect(hubStop(_installed('a005'))), at);
      },
    );

    testWidgets('keeps the row that a search found as it is removed, until '
        'something else is looked for', (tester) async {
      final ids = _names(13);
      final world = RepositoryWorld(
        {'one': ids},
        installed: {for (final id in ids) id: 'one'},
      );
      await _open(tester, world, page: RepositoryPage.installed);
      await _type(tester, 'a003', group: installedGroup);
      expect(_shown(tester, stop: _installed), ['a003']);

      await _remove(tester, _installed('a003'));
      expect(world.installed, isNot(contains('a003')));
      expect(_shown(tester, stop: _installed), ['a003']);
      expect(
        rowSays(tester, extensionToken('a003'), group: installedGroup),
        contains('Removed'),
      );

      await _type(tester, 'a00');
      expect(
        _shown(tester, stop: _installed),
        ids.take(10).toList()..remove('a003'),
      );
    });

    testWidgets('keeps a chosen chip as the only one it takes is removed, and '
        '"All" takes it back', (tester) async {
      final ids = _names(13);
      final world =
          RepositoryWorld(
              {'one': ids},
              installed: {for (final id in ids) id: 'one'},
            )
            ..types = {
              for (final id in ids) id: ['Movie', if (id == 'a005') 'Anime'],
            }
            ..tell();
      await _open(tester, world, page: RepositoryPage.installed);
      expect(_chips(tester), ['[All 13]', 'Anime']);
      await _tap(tester, _chip('kind-anime', group: installedGroup));
      expect(_shown(tester, stop: _installed), ['a005']);

      await _remove(tester, _installed('a005'));
      expect(_shown(tester, stop: _installed), ['a005']);
      expect(_chips(tester).last, '[Anime]');
      await _tap(tester, _chip('all', group: installedGroup));
      expect(_shown(tester, stop: _installed), ids);
      expect(tester.takeException(), isNull);
    });

    testWidgets('keeps the row of the last one that is removed, and is the hub '
        'the next time', (tester) async {
      final world = RepositoryWorld(
        {
          'one': ['ash', 'bay'],
        },
        installed: {'ash': 'one', 'bay': 'one'},
      );
      final panes = await _open(tester, world, page: RepositoryPage.installed);
      final at = {
        for (final id in ['ash', 'bay'])
          id: tester.getRect(hubStop(_installed(id))),
      };
      for (final id in at.keys) {
        await _remove(tester, _installed(id));
        expect(find.byType(RepositoryPage), findsOneWidget, reason: id);
        expect(tester.getRect(hubStop(_installed(id))), at[id]);
        expect(
          rowSays(tester, extensionToken(id), group: installedGroup),
          contains('Removed'),
        );
      }
      expect(world.installed, isEmpty);
      expect(panes.page, RepositoryPage.installed);

      panes.show(null);
      await _settle(tester);
      expect(hubStop(installedRow), findsNothing);
      panes.show(RepositoryPage.installed);
      await _settle(tester);
      expect(panes.page, isNull);
      expect(find.byType(RepositoryPage), findsNothing);
      expect(find.byType(ExtensionHubPage), findsOneWidget);
    });

    group('tells that updates come from another source', () {
      const moved = 'Updates now come from Harbour';

      /// A check took "ash" to the repository "two".
      RepositoryWorld world() => RepositoryWorld(
        {
          'one': ['ash', 'bay'],
          'two': ['ash', 'bay'],
        },
        installed: {'ash': 'two', 'bay': 'one'},
      )..stage.sources.moves('ash', to: 'two');
      final told = [
        {idOf('ash').id: tokenOf('two')},
      ];

      testWidgets('and neither the hub nor a repository does', (tester) async {
        final now = world();
        final panes = await _open(tester, now, onHub: true);
        for (final page in [null, tokenOf('two'), _one]) {
          panes.show(page);
          await _settle(tester);
          expect(find.textContaining(moved), findsNothing, reason: '$page');
          expect(now.stage.sources.seen, isEmpty, reason: '$page');
        }

        panes.show(RepositoryPage.installed);
        await _settle(tester);
        expect(
          rowSays(tester, extensionToken('ash'), group: installedGroup),
          contains(moved),
        );
        expect(now.stage.sources.seen, told);
      });

      testWidgets('and so does a search on the hub', (tester) async {
        final now = world();
        await _open(tester, now, onHub: true);
        await _type(tester, 'bay', group: hubGroup);
        expect(find.textContaining(moved), findsNothing);
        expect(now.stage.sources.seen, isEmpty);
        await _type(tester, 'ash', group: hubGroup);
        expect(find.textContaining(moved), findsOneWidget);
        expect(now.stage.sources.seen, told);
      });
    });
  });

  group('on a TV', () {
    /// The page that the hub's row [row] opens, open from it.
    Future<HubRemote> open(
      WidgetTester tester,
      RepositoryWorld world,
      String row,
    ) async {
      final remote = await HubRemote.open(tester, world.stage);
      await remote.press('R');
      await remote.place(row);
      await remote.press('O');
      expect(find.byType(RepositoryPage), findsOneWidget);
      return remote;
    }

    testWidgets(
      '↓ goes from the buttons to the search, the chips and the rows, '
      'and ↑ the same way back; Back is the hub, on its row',
      (tester) async {
        final row = rowStop(_one);
        final remote = await open(tester, _world(), row);
        final way = [
          '$_group.install-all',
          '$_group.search',
          _chip('all'),
          _listed('a000'),
        ];
        await remote.place(way.first);
        for (final stop in way.skip(1)) {
          expect(await remote.to('D'), stop);
        }
        for (final stop in way.reversed.skip(1)) {
          expect(await remote.to('U'), stop);
        }

        await remote.press('B');
        expect(find.byType(RepositoryPage), findsNothing);
        expectFocus(row);
      },
    );

    testWidgets('← and → walk the chips, OK narrows, and the arrows come back to '
        'the chip that was left', (tester) async {
      final remote = await open(tester, _world(), rowStop(_one));
      final chips = [
        for (final name in [
          'all',
          'there',
          'kind-movie',
          'kind-series',
          'kind-asiandrama',
          'language',
        ])
          _chip(name),
      ];
      await remote.place(chips.first);
      for (final chip in chips.skip(1)) {
        expect(await remote.to('R'), chip);
      }
      expect(await remote.to('R'), chips.last, reason: 'the last one stays');
      for (final chip in chips.reversed.skip(1)) {
        expect(await remote.to('L'), chip);
      }

      await remote.press('RRR O');
      expectFocus(_chip('kind-series'));
      expect(_chips(tester), contains('[Series]'));
      expect(await remote.to('D'), _listed('a004'));
      expect(await remote.to('U'), _chip('kind-series'));

      // The languages are a panel there, which gives the focus back. The kit
      // has a menu's rows nearer to the side than [HubRemote] lets a page's be.
      await remote.press('RR');
      expectFocus(_chip('language'));
      await press(tester, 'O');
      await _settle(tester);
      expect(_offered(tester), ['[All]', 'English', 'German']);
      await press(tester, 'DDO');
      await _settle(tester);
      expect(find.byType(NfMenuRow), findsNothing);
      expectFocus(_chip('language'));
      expect(_chips(tester), containsAll(['[Series]', '[Language: German]']));
    });

    testWidgets('the page of all that is installed has the search on top, and '
        'Back is the hub, on its row', (tester) async {
      final ids = _names(13);
      final remote = await open(
        tester,
        RepositoryWorld(
            {'one': ids},
            installed: {for (final id in ids) id: 'one'},
          )
          ..types = {
            'a003': ['Movie'],
          }
          ..tell(),
        installedRow,
      );
      expectFocus(_installed('a000'));
      final chip = _chip('all', group: installedGroup);
      const search = '$installedGroup.search';
      for (final stop in [chip, search, search]) {
        expect(await remote.to('U'), stop);
      }
      for (final stop in [chip, _installed('a000')]) {
        expect(await remote.to('D'), stop);
      }
      await remote.press('B');
      expect(find.byType(RepositoryPage), findsNothing);
      expectFocus(installedRow);
    });
  });
}
