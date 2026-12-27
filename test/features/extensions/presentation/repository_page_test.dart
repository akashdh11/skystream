// The page of one repository (plan 6C-8): how it opens, what it says of a list
// that isn't there, what counts as seen, "Install all" from the press to its
// end, its removal, and what never moves. What stands on it for what is known is
// the domain's tests', and how "Install all" goes on is `install_all_test`'s.
// Every repository and extension is made up.
import 'package:flutter/semantics.dart' show SemanticsNode;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_core/sky_core.dart' show SettingsPage;
import 'package:sky_data/sky_data.dart' show ExtensionRepository;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, focusedStopId, press;
import 'package:skystream/common/settings/settings.dart'
    show SettingsBodyLink, SettingsBodyPlace;
import 'package:skystream/common/widgets/focus_follow.dart' show focusShows;
import 'package:skystream/features/extensions/domain/fault_way.dart'
    show githubFileServer;
import 'package:skystream/features/extensions/extensions.dart';
import 'package:skystream/features/extensions/presentation/hub_row.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../../support/app_golden.dart';
import '../../../support/page_names.dart' show expectLive;
import '../../../support/settings_frame.dart';
import '../domain/support/hub_shelf.dart';
import '../support/hub_fakes.dart';
import '../support/hub_pump.dart';
import '../support/repository_world.dart';

final String _one = tokenOf('one');
final String _group = '$hubGroup-$_one';
final String _all = '$_group.install-all';

/// What opens its search, in the header.
final String _find = '$_group.find';

String _stop(String id, [String repository = 'one']) =>
    '$hubGroup-${tokenOf(repository)}.${listedKey(repository, id)}.open';
Finder _row(String id) => hubStop(_stop(id));

/// Settings beside its list, as far as the hub needs it: the hub, or the page of
/// its own that is open in it.
class _Panes extends StatefulWidget {
  const _Panes({this.page, this.chosen = true});

  final String? page;
  final bool chosen;

  @override
  State<_Panes> createState() => _PanesState();
}

class _PanesState extends State<_Panes> {
  late String? page = widget.page;
  final SettingsBodyLink _link = SettingsBodyLink();
  int _turns = 0;

  /// The window turns: the same page is built anew.
  void turn() => setState(() => _turns++);

  void go(String? to) => setState(() => page = to);

  /// As Settings closes a page: the focus goes back to the row that opened it.
  void close() {
    FocusMemory.of(context)
        .remember(FocusMemory.routeKeyOf(context), hubGroup, rowStop(page!));
    go(null);
    if (focusShows) FocusEngine.of(context).requestEntry(hubGroup);
  }

  @override
  Widget build(BuildContext context) {
    final page = this.page;
    final group = page == null ? hubGroup : '$hubGroup-$page';
    return SettingsBodyPlace(
      chosen: widget.chosen,
      page: page,
      link: _link,
      choose: () {},
      open: go,
      close: page == null ? null : close,
      child: HubUnderHeader(
        HubSystem.skystream,
        child: FocusGroup(
          key: ValueKey((group, _turns)),
          id: group,
          kind: FocusGroupKind.list,
          child: const ExtensionPages(hub: HubSystem.skystream),
        ),
      ),
    );
  }
}

/// Puts the focus on the stop [id] of the repository's page, as the keys would.
Future<void> _focusOn(WidgetTester tester, String id) async {
  final page = tester.element(find.byType(RepositoryPage));
  InputModalityScope.revealFocus(page);
  final route = FocusMemory.routeKeyOf(page);
  expect(FocusEngine.of(page).focusStop(route, id), isTrue, reason: id);
  await tester.pump();
}

Future<void> _settle(WidgetTester tester) async {
  // Not `pumpAndSettle`: a spinner never settles.
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<_PanesState> _open(
  WidgetTester tester,
  HubStage stage, {
  String? page,
  bool chosen = true,
  FormFactorPreset preset = FormFactorPreset.desktop,
  Size? size,
  double textScale = 1,
  Locale? locale,
}) async {
  await pumpHub(
    tester,
    stage,
    preset: preset,
    size: size,
    textScale: textScale,
    locale: locale,
    page: _Panes(page: page ?? _one, chosen: chosen),
  );
  await _settle(tester);
  return tester.state<_PanesState>(find.byType(_Panes));
}

/// Every text on the screen, joined.
String _texts(WidgetTester tester) => tester
    .widgetList<RichText>(find.byType(RichText))
    .map((text) => text.text.toPlainText())
    .join('\n');

NfButton _button(WidgetTester tester, String stop) => tester.widget<NfButton>(
  find.byWidgetPredicate((it) => it is NfButton && it.stopId == stop),
);

Future<void> _tap(WidgetTester tester, String stop) async {
  await tester.tap(hubStop(stop));
  await _settle(tester);
}

/// Presses [action] in the "…" menu, which has what a TV has beside "Install
/// all".
Future<void> _choose(WidgetTester tester, String action) async {
  await _tap(tester, '$_group.options');
  await tester.tap(find.text(action));
  await _settle(tester);
}

/// What the "…" menu offers, which it is closed again after.
Future<List<String>> _offered(WidgetTester tester) async {
  await _tap(tester, '$_group.options');
  final said = [
    for (final row in tester.widgetList<NfMenuRow>(find.byType(NfMenuRow)))
      row.label,
  ];
  await tester.tapAt(const Offset(4, 4));
  await _settle(tester);
  expect(find.byType(NfMenuRow), findsNothing);
  return said;
}

List<String> _names(int count) => [
  for (var i = 0; i < count; i++) 'a${'$i'.padLeft(3, '0')}',
];

ScrollPosition _scroll(WidgetTester tester) => tester
    .state<ScrollableState>(
      find
          .descendant(
            of: find.byType(RepositoryPage),
            matching: find.byType(Scrollable),
          )
          .first,
    )
    .position;

void main() {
  setUpAll(loadAppTestFonts);

  group('it opens', () {
    testWidgets('from its row on the hub, and Back is the hub again with the '
        'focus on that row', (tester) async {
      final world = RepositoryWorld({
        'one': ['ash', 'bay'],
        'two': ['cove'],
      });
      await pumpHub(
        tester,
        world.stage,
        preset: FormFactorPreset.desktop,
        page: const _Panes(),
      );
      await _settle(tester);
      final page = tester.element(find.byType(ExtensionHubPage));
      InputModalityScope.revealFocus(page);
      final route = FocusMemory.routeKeyOf(page);
      final engine = FocusEngine.of(page);
      expect(engine.focusStop(route, rowStop(_one)), isTrue);
      await tester.pump();
      await press(tester, 'O');
      await _settle(tester);
      expect(find.byType(RepositoryPage), findsOneWidget);
      expect(_row('ash'), findsOneWidget);
      expect(_texts(tester), contains('2 providers'));

      tester.state<_PanesState>(find.byType(_Panes)).close();
      await _settle(tester);
      expect(find.byType(RepositoryPage), findsNothing);
      expectFocus(rowStop(_one));
    });

    testWidgets('under its own name, at a place that holds its token and no '
        'address', (tester) async {
      final world = RepositoryWorld({
        'one': ['ash'],
      });
      await pumpHub(
        tester,
        world.stage,
        page: settingsPageAt('skystream/$_one'),
      );
      await _settle(tester);
      expect(
        find.widgetWithText(NfPageHeader, 'Nimbus Official'),
        findsOneWidget,
      );
      expect(find.byType(RepositoryPage), findsOneWidget);
    });

    testWidgets(
      'waits for the shelf before it says that nothing has its token',
      (tester) async {
        final stage = HubStage();
        await _open(tester, stage, page: tokenOf('gone'));
        expect(find.byType(RepositoryPage), findsOneWidget);
        expect(find.byType(NfSkeleton), findsWidgets);

        stage.shelve(shelfOf(repositories: null));
        await _settle(tester);
        expect(find.byType(RepositoryPage), findsOneWidget);

        stage.shelve(
          shelfOf(
            repositories: [
              repositoryOf('one', items: [itemOf('ash')]),
            ],
          ),
        );
        await _settle(tester);
        expect(find.byType(RepositoryPage), findsNothing);
        expect(find.byType(ExtensionHubPage), findsOneWidget);
      },
    );
  });

  group('a list that is not there', () {
    testWidgets('for its address holds something else now sends to Remove, '
        'which works', (tester) async {
      final world = RepositoryWorld({'one': null})
        ..faults = {'one': faultOf(CatalogFaultCode.changedKind)}
        ..tell();
      await _open(tester, world.stage);
      world.stage.pass.end();
      await _settle(tester);
      expect(_texts(tester), contains('Remove it, then add it again.'));
      expect(hubStop('$_group.way'), findsNothing);
      await _choose(tester, 'Remove');
      await tester.tap(find.widgetWithText(NfButton, 'Remove').last);
      await _settle(tester);
      expect(world.stage.catalog.removed, [addressOf('one')]);
    });

    testWidgets('for GitHub is not reached names the proxy, and goes to '
        'Network', (tester) async {
      final world = RepositoryWorld({'one': null})
        ..faults = {
          'one': faultOf(CatalogFaultCode.noConnection, host: githubFileServer),
        }
        ..tell();
      final navigator = await pumpHub(
        tester,
        world.stage,
        preset: FormFactorPreset.desktop,
        page: _Panes(page: _one),
      );
      await _settle(tester);
      world.stage.pass.end();
      await _settle(tester);
      expect(_texts(tester), contains('turn on GitHub proxy'));
      await _tap(tester, '$_group.way');
      expect(navigator.opened, [SettingsPage.network]);
    });

    testWidgets('is fetched at once, before the others', (tester) async {
      final world = RepositoryWorld({'two': null, 'one': null});
      await _open(tester, world.stage);
      final asked = world.stage.pass;
      expect(asked.isReading, isTrue);
      final reach = asked.asked.reach as CatalogReachUnread;
      expect(
        reach.next(reach.leftOf({addressOf('two'): 1, addressOf('one'): 1})),
        addressOf('one'),
      );
      // The catalog says so once it knows that there is one to fetch.
      asked.checked(0, 2);
      await _settle(tester);
      expect(_texts(tester), contains('Checking'));
      expect(find.byType(NfSkeleton), findsWidgets);

      world.lists = {
        'two': null,
        'one': ['ash'],
      };
      world.tell();
      await _settle(tester);
      expect(_row('ash'), findsOneWidget);
      expect(find.byType(NfSkeleton), findsNothing);
    });

    testWidgets('and could not be read says why, with the way on', (
      tester,
    ) async {
      final world = RepositoryWorld({'one': null})
        ..faults = {'one': faultOf(CatalogFaultCode.timeout)}
        ..tell();
      await _open(tester, world.stage);
      world.stage.pass.end();
      await _settle(tester);
      expect(_texts(tester), contains("Couldn't load"));
      expectLive(
        tester,
        find.descendant(
          of: find.byType(NfInfoNote),
          matching: find.byType(Text),
        ),
      );
      expect(hubStop('$_group.way'), findsOneWidget);
      expect(hubStop(_all), findsNothing);
      expect(await _offered(tester), contains('Remove'));
    });

    testWidgets('at a safe start says so, and Remove works', (tester) async {
      final world = RepositoryWorld({'one': null});
      await pumpHub(
        tester,
        world.stage,
        preset: FormFactorPreset.desktop,
        decision: hubSafeStart,
        page: _Panes(page: _one),
      );
      await _settle(tester);
      expect(world.stage.passes, isEmpty);
      expect(_texts(tester), contains('Not checked yet'));
      expect(await _offered(tester), ['Remove']);
      await _choose(tester, 'Remove');
      expect(find.text('Remove Nimbus Official?'), findsOneWidget);
    });

    testWidgets('any more keeps the rows it had, under the reason', (
      tester,
    ) async {
      final world = RepositoryWorld({
        'one': ['ash', 'bay'],
      });
      await _open(tester, world.stage);
      world
        ..faults = {'one': faultOf(CatalogFaultCode.timeout)}
        ..tell();
      await _settle(tester);
      expect(_row('ash'), findsOneWidget);
      expect(_texts(tester), contains("Couldn't load"));
      expect(hubStop('$_group.way'), findsOneWidget);
    });
  });

  group('what is new', () {
    testWidgets('counts as seen once its rows are there, keeps its mark, and '
        "isn't told of on the hub behind any more", (tester) async {
      final world =
          RepositoryWorld({
              'one': ['ash', 'bay'],
            })
            ..fresh = {'ash'}
            ..tell();
      final panes = await _open(tester, world.stage);
      expect(world.stage.catalog.seen, [addressOf('one')]);
      world
        ..fresh = {}
        ..tell();
      await _settle(tester);
      expect(
        find.descendant(of: _row('ash'), matching: find.text('NEW')),
        findsOneWidget,
      );
      expect(world.stage.catalog.seen, hasLength(1));

      panes.go(null);
      await _settle(tester);
      expect(rowSays(tester, _one), 'Nimbus Official | 2 providers');
      expect(find.text('NEW'), findsNothing);
    });

    testWidgets('is told of on its repository, whose page has it marked', (
      tester,
    ) async {
      final world =
          RepositoryWorld({
              'one': ['ash', 'bay'],
              'two': ['cove'],
            })
            ..fresh = {'ash'}
            ..tell();
      await pumpHub(
        tester,
        world.stage,
        preset: FormFactorPreset.desktop,
        page: const _Panes(),
      );
      await _settle(tester);
      expect(world.stage.catalog.seen, isEmpty);
      expect(rowSays(tester, _one), contains('1 new'));
      expect(rowSays(tester, tokenOf('two')), isNot(contains('new')));
      // It is no row of the hub's.
      expect(find.text('ash'), findsNothing);
      await _tap(tester, rowStop(_one));
      expect(
        find.descendant(of: _row('ash'), matching: find.text('NEW')),
        findsOneWidget,
      );
      expect(world.stage.catalog.seen, [addressOf('one')]);
    });

    testWidgets('does not while the page is only looked at', (tester) async {
      final world =
          RepositoryWorld({
              'one': ['ash'],
            })
            ..fresh = {'ash'}
            ..tell();
      await _open(tester, world.stage, chosen: false);
      expect(world.stage.catalog.seen, isEmpty);
    });
  });

  group('"Install all"', () {
    testWidgets('says how far it is and how it ended, each failure on its row, '
        'and no toast while the page is there', (tester) async {
      final world =
          RepositoryWorld({
              'one': ['ash', 'bay', 'cove'],
            })
            ..failing = {'bay'}
            ..hold(['ash', 'bay', 'cove']);
      await _open(tester, world.stage);
      expect(_button(tester, _all).label, 'Install all (3)');
      await _tap(tester, _all);
      expect(_texts(tester), contains('Installing 1 of 3'));
      expect(_button(tester, _all).label, 'Stop');
      expect(world.stage.catalog.begun, hasLength(2), reason: 'two at a time');

      world.release('ash');
      await _settle(tester);
      expect(_texts(tester), contains('Installing 2 of 3'));
      world
        ..release('bay')
        ..release('cove');
      await _settle(tester);
      // Once: by the page itself, and by no toast.
      expect(find.text('2 installed, 1 failed'), findsOneWidget);
      expect(_button(tester, _all).label, 'Install all (1)');
      expect(
        find.descendant(
          of: _row('bay'),
          matching: find.textContaining("Couldn't install"),
        ),
        findsOneWidget,
      );
    });

    testWidgets('stops, and goes on with what still waited', (tester) async {
      final world = RepositoryWorld({
        'one': ['ash', 'bay', 'cove', 'dune'],
      })..hold(['ash', 'bay']);
      await _open(tester, world.stage);
      await _tap(tester, _all);
      await _tap(tester, _all);
      expect(_button(tester, _all).label, 'Install all (2)');
      world
        ..release('ash')
        ..release('bay');
      await _settle(tester);
      expect(world.stage.catalog.begun, [idOf('ash'), idOf('bay')]);
      await _tap(tester, _all);
      expect(world.stage.catalog.begun, hasLength(4));
      expect(_button(tester, _all).label, 'All installed');
      expect(_button(tester, _all).onPressed, isNull);
    });

    testWidgets('goes on when the page is left, and says how it ended in one '
        'toast', (tester) async {
      final world =
          RepositoryWorld({
              'one': ['ash', 'bay', 'cove'],
            })
            ..failing = {'bay'}
            ..hold(['ash', 'bay', 'cove']);
      final panes = await _open(tester, world.stage);
      await _tap(tester, _all);
      panes.go(null);
      await _settle(tester);
      for (final id in ['ash', 'bay', 'cove']) {
        world.release(id);
        await _settle(tester);
      }
      expect(world.installed.keys, ['ash', 'cove']);
      expect(find.text('2 installed, 1 failed'), findsOneWidget);
    });

    testWidgets(
      'leaves out what is from another repository, and says how many',
      (tester) async {
        final world = RepositoryWorld(
          {
            'one': ['ash', 'bay'],
            'two': ['ash'],
          },
          installed: {'ash': 'two'},
        );
        await _open(tester, world.stage);
        expect(_button(tester, _all).label, 'Install all (1)');
        expect(_texts(tester), contains('1 comes from another repository'));
        expect(_texts(tester), contains('Installed from Harbour'));
        await _tap(tester, _all);
        expect(world.stage.catalog.begun, [idOf('bay')]);
        expect(find.byType(NfButton), findsWidgets);
        expect(
          _texts(tester),
          contains('1 installed · 1 comes from another repository'),
        );
      },
    );
  });

  group('Remove', () {
    testWidgets('says what goes, then the hub stands there, and '
        'one sentence', (tester) async {
      final world = RepositoryWorld({
        'one': ['ash'],
        'two': ['bay'],
      });
      world.stage.catalog.onPlan = (_) async =>
          CatalogRemoval(goes: [idOf('ash')]);
      await _open(tester, world.stage);
      await _choose(tester, 'Remove');
      expect(
        find.text(
          'Removes the repository and the 1 provider installed from it. '
          'The settings, passwords too, stay on this device.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(NfButton, 'Remove').last);
      await _settle(tester);
      expect(world.stage.catalog.removed, [addressOf('one')]);
      expect(find.byType(RepositoryPage), findsNothing);
      expect(hubStop(rowStop(_one)), findsNothing);
      expect(find.text('Removed Nimbus Official'), findsOneWidget);
    });

    testWidgets('by the keys leads them to the row beside the one that went', (
      tester,
    ) async {
      final world = RepositoryWorld({
        'one': ['ash'],
        'two': ['bay'],
      });
      await _open(tester, world.stage);
      Future<void> pressOn(String stop) async {
        final at = tester.element(hubStop(stop));
        InputModalityScope.revealFocus(at);
        expect(
          FocusEngine.of(at).focusStop(FocusMemory.routeKeyOf(at), stop),
          isTrue,
          reason: stop,
        );
        await tester.pump();
        await press(tester, 'O');
        await _settle(tester);
      }

      await pressOn('$_group.options');
      // Refresh, then Remove.
      await pressOn('menu.1');
      await pressOn('confirm.ok');
      expect(find.byType(RepositoryPage), findsNothing);
      expectFocus(rowStop(tokenOf('two')));
    });

    // What its extensions left behind (6C-14): no key reaches the toast, and a
    // TV's has no action.
    for (final preset in [FormFactorPreset.desktop, FormFactorPreset.tv]) {
      testWidgets('where they left settings, leads the keys to its own row in '
          'the hub, which stands there and offers to delete them, on a '
          '${preset.name}', (tester) async {
        final world = RepositoryWorld({
          'one': ['ash'],
          'six': ['bay'],
        });
        world.stage.catalog
          ..keeping.add(idOf('ash'))
          ..onPlan = (_) async => CatalogRemoval(goes: [idOf('ash')]);
        await _open(tester, world.stage, preset: preset);
        Future<void> pressOk(String then) async {
          await press(tester, 'O');
          await _settle(tester);
          expectFocus(then);
        }

        if (preset.isTv) {
          await _focusOn(tester, '$_group.remove');
        } else {
          await _focusOn(tester, '$_group.options');
          await pressOk('menu.0');
          await press(tester, 'D');
          expectFocus('menu.1');
        }
        await pressOk('confirm.cancel');
        await press(tester, 'R');
        await pressOk(rowStop(_one));
        expect(find.byType(RepositoryPage), findsNothing);
        expect(
          rowSays(tester, _one),
          'Nimbus Official | Removed · 1 left settings behind',
        );
        expect(find.text('Removed Nimbus Official'), findsOneWidget);
        expect(
          find.text('Delete its settings'),
          preset.isTv ? findsNothing : findsOneWidget,
        );
        expect(
          tester.getTopLeft(hubStop(rowStop(_one))).dy,
          lessThan(tester.getTopLeft(hubStop(rowStop(tokenOf('six')))).dy),
        );

        await pressOk('menu.0');
        await pressOk('confirm.cancel');
        await press(tester, 'R');
        await pressOk(rowStop(_one));
        expect(world.stage.catalog.forgotten, [idOf('ash')]);
        expect(rowSays(tester, _one), 'Nimbus Official | Removed');
      });
    }

    testWidgets('asks anew when something changed, also where a turn has built '
        'another page under the question', (tester) async {
      final world = RepositoryWorld({
        'one': ['ash', 'bay'],
        'two': ['cove'],
      });
      final now = CatalogRemoval(goes: [idOf('ash'), idOf('bay')]);
      final remove = world.stage.catalog.onRemove!;
      world.stage.catalog
        ..onPlan = ((_) async => CatalogRemoval(goes: [idOf('ash')]))
        ..onRemove = (url) async {
          if (world.stage.catalog.planned.last != now) {
            throw CatalogRemovalChanged(now);
          }
          // The page that asked has gone: the other one closes as the shelf
          // lists it no more.
          await remove(url);
        };
      final panes = await _open(tester, world.stage);
      await _choose(tester, 'Remove');
      panes.turn();
      await _settle(tester);
      await tester.tap(find.widgetWithText(NfButton, 'Remove').last);
      await _settle(tester);
      expect(
        find.textContaining('Something has changed meanwhile.'),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(NfButton, 'Remove').last);
      await _settle(tester);
      expect(world.stage.catalog.planned.last, now);
      expect(find.byType(RepositoryPage), findsNothing);
      expect(find.text('Removed Nimbus Official'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('ends what "Install all" still had before it', (tester) async {
      final world = RepositoryWorld({
        'one': ['ash', 'bay', 'cove', 'dune'],
        'two': ['east'],
      })..hold(['ash', 'bay']);
      await _open(tester, world.stage);
      await _tap(tester, _all);
      await _choose(tester, 'Remove');
      await tester.tap(find.widgetWithText(NfButton, 'Remove').last);
      await _settle(tester);
      world
        ..release('ash')
        ..release('bay');
      await _settle(tester);
      expect(
        world.stage.catalog.begun,
        isNot(anyOf(contains(idOf('cove')), contains(idOf('dune')))),
      );
    });

    testWidgets('of a repository that something else removed closes its page', (
      tester,
    ) async {
      final world = RepositoryWorld({
        'one': ['ash'],
        'two': ['bay'],
      });
      await _open(tester, world.stage);
      world
        ..lists = {
          'two': ['bay'],
        }
        ..tell();
      await _settle(tester);
      expect(find.byType(RepositoryPage), findsNothing);
      expect(find.byType(ExtensionHubPage), findsOneWidget);
    });
  });

  group('nothing jumps', () {
    testWidgets('as the list changes: what is new to it goes to the end', (
      tester,
    ) async {
      final world = RepositoryWorld({
        'one': ['bay', 'cove'],
      });
      await _open(tester, world.stage);
      final before = [
        tester.getRect(_row('bay')),
        tester.getRect(_row('cove')),
      ];
      world
        ..lists = {
          'one': ['ash', 'bay', 'cove'],
        }
        ..tell();
      await _settle(tester);
      expect(
        [
          tester.getRect(_row('bay')).topLeft,
          tester.getRect(_row('cove')).topLeft,
        ],
        [for (final rect in before) rect.topLeft],
      );
      expect(
        tester.getTopLeft(_row('ash')).dy,
        greaterThan(tester.getTopLeft(_row('cove')).dy),
      );
    });

    testWidgets('as the reason comes over a list that is scrolled', (
      tester,
    ) async {
      final world = RepositoryWorld({'one': _names(40)});
      await _open(tester, world.stage, preset: FormFactorPreset.phonePortrait);
      _scroll(tester).jumpTo(900);
      await _settle(tester);
      final shown = [
        for (final id in _names(40))
          if (_row(id).evaluate().isNotEmpty) id,
      ];
      final id = shown[shown.length ~/ 2];
      final before = tester.getTopLeft(_row(id)).dy;
      world
        ..faults = {'one': faultOf(CatalogFaultCode.timeout)}
        ..tell();
      await tester.pump();
      await tester.pump();
      expect(tester.getTopLeft(_row(id)).dy, moreOrLessEquals(before));
    });
  });

  group('the search', () {
    testWidgets('is there from thirteen on, finds, and is emptied by Back', (
      tester,
    ) async {
      final small = RepositoryWorld({'one': _names(12)});
      await _open(tester, small.stage);
      expect(hubStop(_find), findsNothing);
      await tester.pumpWidget(const SizedBox());

      final world = RepositoryWorld({'one': _names(13)});
      await _open(tester, world.stage);
      expect(hubStop(_find), findsOneWidget);
      await typeInSearch(tester, 'a012', group: _group);
      await _settle(tester);
      expect(find.byType(HubRowView), findsOneWidget);
      expect(_row('a012'), findsOneWidget);
      expect(_button(tester, _all).label, 'Install all (13)');
      await tester.enterText(find.byType(EditableText), 'nothing like it');
      await _settle(tester);
      expect(find.textContaining('No provider matches'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await _settle(tester);
      expect(find.byType(HubRowView), findsWidgets);
      expect(find.byType(RepositoryPage), findsOneWidget);
    });
  });

  group('a collection', () {
    // The shelf names one of the two for a repository that both list.
    testWidgets('says nothing of what is missing beside another collection', (
      tester,
    ) async {
      final stage = HubStage(
        shelf: shelfOf(
          repositories: [
            repositoryOf(
              'one',
              title: 'Nimbus Official',
              from: 'Weather',
              items: [itemOf('ash')],
            ),
            for (final (id, title) in [('sky', 'Weather'), ('sea', 'Tides')])
              repositoryOf(
                id,
                title: title,
                kind: ExtensionRepository.collectionKind,
                items: null,
                follows: 2,
              ),
          ],
        ),
      );
      await pumpHub(
        tester,
        stage,
        preset: FormFactorPreset.desktop,
        page: const _Panes(),
      );
      await _settle(tester);
      await _tap(tester, rowStop(tokenOf('sky')));
      expect(find.text('Brought these repositories'), findsOneWidget);
      expect(find.textContaining("aren't here"), findsNothing);
      expect(find.textContaining("isn't here"), findsNothing);
    });

    testWidgets('has a detail and no page: what it brought, and "Stop '
        'following"', (tester) async {
      final stage = HubStage(
        shelf: shelfOf(
          repositories: [
            repositoryOf(
              'one',
              title: 'Nimbus Official',
              from: 'Weather',
              items: [itemOf('ash')],
            ),
            repositoryOf('two', title: 'Harbour', items: [itemOf('bay')]),
            repositoryOf(
              'sky',
              title: 'Weather',
              kind: ExtensionRepository.collectionKind,
              items: null,
              follows: 3,
            ),
          ],
        ),
      );
      await pumpHub(
        tester,
        stage,
        preset: FormFactorPreset.desktop,
        page: const _Panes(),
      );
      await _settle(tester);
      await _tap(tester, rowStop(tokenOf('sky')));
      expect(find.byType(RepositoryPage), findsNothing);
      const detail = '$hubGroup-detail';
      expect(hubStop('$detail.stop'), findsOneWidget);
      expect(find.text('Brought these repositories'), findsOneWidget);
      expect(find.text('Nimbus Official'), findsNWidgets(2));
      expect(find.text('Harbour'), findsOneWidget);
      expect(find.text("2 more that it lists aren't here."), findsOneWidget);
      await _tap(tester, '$detail.stop');
      expect(find.text('Stop following Weather?'), findsOneWidget);
      await tester.tap(find.widgetWithText(NfButton, 'Stop following').last);
      await _settle(tester);
      expect(stage.catalog.removed, [addressOf('sky')]);
      expect(hubStop('$detail.stop'), findsNothing);
    });
  });

  group('what a person presses', () {
    // The repository moved: its old address was removed, and "ash" left its
    // settings, which the install keeps from the new copy (6C-13).
    testWidgets('"Install all" takes what left settings from an address that '
        'is gone', (tester) async {
      final world = RepositoryWorld({
        'one': ['ash', 'bay'],
      });
      world.stage.plugins.left('ash', from: 'old');
      world.stage.catalog.keeping.add(idOf('ash'));
      await _open(tester, world.stage);
      expect(_button(tester, _all).label, 'Install all (2)');
      await _tap(tester, _all);
      expect(_texts(tester), isNot(contains('another repository')));
      expect(
        world.stage.catalog.begun,
        unorderedEquals([idOf('ash'), idOf('bay')]),
      );
      expect(_button(tester, _all).label, 'All installed');
    });

    // As it ends: with the same fault, and with one that has no way on.
    for (final (end, next) in [
      (CatalogFaultCode.timeout, 'way'),
      (CatalogFaultCode.notFound, 'refresh'),
    ]) {
      testWidgets('"Try again" on a television keeps the focus while it works, '
          'and leaves it on "$next" after a ${end.name}', (tester) async {
        final world = RepositoryWorld({'one': null})
          ..faults = {'one': faultOf(CatalogFaultCode.timeout)}
          ..tell();
        await _open(tester, world.stage, preset: FormFactorPreset.tv);
        // The page's own reading of the list, and the hub's own check after it.
        for (var i = 0; i < 5; i++) {
          for (final pass in world.stage.passes.toList()) {
            pass.end();
          }
          await _settle(tester);
        }
        await _focusOn(tester, '$_group.way');
        final before = world.stage.passes.length;
        await press(tester, 'O');
        await _settle(tester);
        expect(
          world.stage.passes.length,
          greaterThan(before),
          reason: 'it checks',
        );
        expect(world.stage.pass.isOver, isFalse);
        expect(focusedStopId(), isNot('$_group.remove'));
        expectFocus('$_group.way');

        world
          ..faults = {'one': faultOf(end)}
          ..tell();
        world.stage.pass.end();
        await _settle(tester);
        expectFocus('$_group.$next');
      });
    }

    testWidgets('an install that ends builds its own row, the next one and the '
        'head, and not the page', (tester) async {
      final names = _names(40);
      final world = RepositoryWorld({'one': names})..hold(names);
      await _open(tester, world.stage);
      await _tap(tester, _all);
      expect(world.stage.catalog.begun, [idOf('a000'), idOf('a001')]);
      final shown = find.byType(HubRowView).evaluate().length;
      expect(shown, greaterThan(5));

      final built = <Widget>[];
      debugOnRebuildDirtyWidget = (element, _) => built.add(element.widget);
      world.release('a000');
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      debugOnRebuildDirtyWidget = null;
      final keys = {
        for (final row in built.whereType<HubRowView>()) row.rowKey,
      };
      expect(keys, {listedKey('one', 'a000'), listedKey('one', 'a002')});
    });

    testWidgets('one that failed, and that the person installs then, is no '
        'failure of the end', (tester) async {
      final world =
          RepositoryWorld({
              'one': ['ash', 'bay', 'cove'],
            })
            ..failing = {'ash'}
            ..hold(['bay', 'cove']);
      await _open(tester, world.stage);
      await _tap(tester, _all);
      expect(_texts(tester), contains("Couldn't install"));
      world.failing = {};
      await _tap(tester, '${_stop('ash')}.control');
      world.release('bay');
      await _settle(tester);
      world.release('cove');
      await _settle(tester);
      expect(world.installed.keys, unorderedEquals(['ash', 'bay', 'cove']));
      expect(_button(tester, _all).label, 'All installed');
      expect(_texts(tester), contains('3 installed'));
      expect(_texts(tester), isNot(contains('1 failed')));
    });

    testWidgets('one that its list has dropped by then says so, and is not '
        'installed', (tester) async {
      // It is there from another repository: here is a copy of it.
      final world = RepositoryWorld(
        {
          'one': ['ash', 'bay'],
          'two': ['ash'],
        },
        installed: {'ash': 'two'},
      );
      await _open(tester, world.stage);
      final control = hubStop('${_stop('ash')}.control');
      expect(control, findsOneWidget);
      world
        ..lists = {
          'one': ['bay'],
          'two': ['ash'],
        }
        ..tell();
      // The list has come, and the row not gone yet.
      await tester.idle();
      await tester.tap(control);
      await _settle(tester);
      expect(world.stage.catalog.begun, isEmpty);
      expect(_texts(tester), contains("Couldn't install"));
      expect(
        _texts(tester),
        contains(AppLocalizationsEn().catalogErrorNotListed),
      );
    });

    testWidgets('a shelf that cannot be read says so, with a way on', (
      tester,
    ) async {
      final stage = HubStage()..breakShelf(StateError('made up'));
      await _open(tester, stage);
      expect(find.byType(RepositoryPage), findsOneWidget);
      expect(find.byType(NfSkeleton), findsNothing);
      expect(
        find.descendant(
          of: find.byType(RepositoryPage),
          matching: find.byType(NfButton),
        ),
        findsWidgets,
      );
    });
  });

  group('for everybody', () {
    for (final (name, locale, scale, preset) in [
      ('in Kannada', const Locale('kn'), 1.0, FormFactorPreset.phonePortrait),
      (
        'in Hindi at 200 %',
        const Locale('hi'),
        2.0,
        FormFactorPreset.phonePortrait,
      ),
      ('in Arabic', const Locale('ar'), 1.0, FormFactorPreset.phonePortrait),
      (
        'at 200 % beside the list',
        const Locale('en'),
        2.0,
        FormFactorPreset.desktop,
      ),
      ('on a TV', const Locale('en'), 1.0, FormFactorPreset.tv),
    ]) {
      testWidgets('nothing is cut off $name', (tester) async {
        final world =
            RepositoryWorld(
                {
                  'one': ['ash', 'bay', 'cove'],
                  'two': ['cove'],
                },
                installed: {'cove': 'two', 'bay': 'one'},
              )
              ..words = {
                'one':
                    'Films and series from public archives, looked after by a '
                        'few people who like old cameras. ' *
                    8,
              }
              ..faults = {'one': faultOf(CatalogFaultCode.timeout)}
              ..tell();
        await _open(
          tester,
          world.stage,
          preset: preset,
          locale: locale,
          textScale: scale,
        );
        expect(tester.takeException(), isNull);
        expect(hubStop('$_group.more'), findsOneWidget);
        await tester.ensureVisible(hubStop('$_group.more'));
        await _tap(tester, '$_group.more');
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('Right stays on the one button, and Down leaves it', (
      tester,
    ) async {
      final world = RepositoryWorld({
        'one': ['ash', 'bay'],
      });
      await _open(tester, world.stage);
      await _focusOn(tester, _all);
      for (final (key, stop) in [
        ('R', _all),
        ('D', _stop('ash')),
        ('U', _all),
      ]) {
        await press(tester, key);
        expectFocus(stop);
      }
    });

    testWidgets(
      "a long description's More lies on the way as it stands: over the "
      'buttons',
      (tester) async {
        final world =
            RepositoryWorld({
                'one': ['ash', 'bay'],
              })
              ..words = {'one': 'A long description. ' * 40}
              ..tell();
        await _open(tester, world.stage);
        await _focusOn(tester, _all);
        for (final (key, stop) in [
          ('U', '$_group.more'),
          ('D', _all),
          ('D', _stop('ash')),
        ]) {
          await press(tester, key);
          expectFocus(stop);
        }
      },
    );

    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tabletLandscape,
      FormFactorPreset.desktop,
    ]) {
      testWidgets('a ${preset.name} has Refresh and Remove in one menu', (
        tester,
      ) async {
        final world = RepositoryWorld({
          'one': ['ash'],
        });
        await _open(tester, world.stage, preset: preset);
        for (final id in ['refresh', 'remove']) {
          expect(hubStop('$_group.$id'), findsNothing, reason: id);
        }
        expect(await _offered(tester), ['Refresh', 'Remove']);
        await _choose(tester, 'Refresh');
        expect(world.stage.pass.asked.reach, isA<CatalogReach>());
        await _choose(tester, 'Remove');
        expect(find.text('Remove Nimbus Official?'), findsOneWidget);
      });
    }

    testWidgets('no address shows, in a text, a label, a stop or a log line', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final world =
          RepositoryWorld({
              'one': ['ash'],
            })
            ..faults = {'one': faultOf(CatalogFaultCode.timeout)}
            ..tell();
      await _open(tester, world.stage);
      final labels = <String>[];
      void visit(SemanticsNode node) {
        labels.add('${node.label} ${node.value} ${node.hint} ${node.tooltip}');
        node.visitChildren((child) {
          visit(child);
          return true;
        });
      }

      visit(tester.semantics.find(find.byType(RepositoryPage)));
      final stops = [
        for (final element in find.byType(FocusStop).evaluate())
          (element.widget as FocusStop).id,
      ];
      expect(
        [_texts(tester), ...labels, ...stops, ...world.stage.log].join('\n'),
        isNot(contains('k3y7q2m9x')),
      );
      semantics.dispose();
    });
  });
}
