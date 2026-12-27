// CloudStream's hub as a page (plan 6D-6), where it differs from SkyStream's:
// its words, what waits while it is off, what an extension brings, who added a
// repository, and the extensions' own windows from the press to what came of
// them. What both have in common is `hub_page_test`'s, and the switch's row is
// `hub_switch_test`'s. The extensions are on the page of all that is installed.
// Every extension and host is made up.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_core/sky_core.dart' show ExtensionSystem, SafeStartDecision;
import 'package:sky_data/sky_data.dart'
    show ExtensionFailureKinds, ExtensionIds, PrefKeys;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CatalogFaultCode,
        CatalogItemState,
        CatalogItemStep,
        CatalogRemoval,
        CatalogUnreachable,
        ShelfStatus,
        ShelfView;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, focusedStopId, press;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/extensions/extension_contents.dart';
import 'package:skystream/common/extensions/extension_waits.dart'
    show hubChecksOf, hubWaiting;
import 'package:skystream/common/extensions/extension_windows.dart';
import 'package:skystream/common/extensions/host_checks.dart'
    show HostCheckState;
import 'package:skystream/features/extensions/domain/hub_system.dart';
import 'package:skystream/features/extensions/extensions.dart'
    show RepositoryPage;
import 'package:skystream/features/extensions/presentation/extension_detail.dart'
    show ExtensionDetail;
import 'package:skystream/features/extensions/presentation/hub_row.dart'
    show HubRowView;

import '../../../support/app_golden.dart' show loadAppTestFonts;
import '../../../support/browser_probe.dart';
import '../domain/support/hub_shelf.dart';
import '../support/cloudstream_hub.dart';
import '../support/detail_world.dart' show settle;
import '../support/hub_fakes.dart';
import '../support/hub_pump.dart';
import '../support/hub_showcase.dart' show ago;

const _group = 'settings-cloudstream';
const _detail = '$_group-detail';

/// The page of all that is installed.
const _installed = RepositoryPage.installed;
const _hub = HubSystem.cloudstream;
final _key = PrefKeys.cloudStreamEnabled.name;

/// The hub with four installed extensions, of which `gear` has settings,
/// `tools` brings no provider and `old` waits for version 13, and one that
/// isn't installed; `gear` brought the second repository.
final class _Cloud {
  _Cloud(this.tester, {ShelfView? shelf}) {
    stage.shelve(cloudStreamed(shelf ?? _shelf()));
    side
      ..hasWindow.value = {
        cloudIdOf('gear'): true,
        cloudIdOf('plain'): false,
        cloudIdOf('tools'): false,
      }
      ..contents.value = {
        cloudIdOf('gear'): const ExtensionContents(
          providers: ['Alpha', 'Beta'],
        ),
        cloudIdOf('plain'): const ExtensionContents(providers: ['Gamma']),
        cloudIdOf('tools'): const ExtensionContents(isUtility: true),
      }
      ..adders.put('two', cloudIdOf('gear'));
  }

  final WidgetTester tester;
  final HubStage stage = HubStage(system: ExtensionSystem.cloudstream);
  CloudStreamSide get side => stage.cloudStream;
  StagedWindows get windows => side.windows;

  /// The hub, or its page [page]: a repository's, by its name, or [_installed].
  Future<void> open({
    bool isOn = true,
    String? page,
    FormFactorPreset preset = FormFactorPreset.phonePortrait,
    Size? size,
    double textScale = 1,
    Locale? locale,
    SafeStartDecision decision = SafeStartDecision.normal,
  }) async {
    // A test that opens a second one starts afresh.
    await tester.pumpWidget(const SizedBox.shrink());
    await pumpHub(
      tester,
      stage,
      preset: preset,
      size: size,
      textScale: textScale,
      locale: locale,
      decision: decision,
      prefs: {_key: isOn},
      page: HubPanes(_hub, page: _placeOf(page)),
    );
    await settle(tester);
  }

  static String? _placeOf(String? page) =>
      page == null || page == _installed ? page : tokenOf(page);

  HubPanesState get _panes => tester.state(find.byType(HubPanes));

  /// Goes to the page [to], as [open] has them, or back to the hub.
  Future<void> go(String? to) async {
    _panes.show(_placeOf(to));
    await settle(tester);
  }

  /// The row of an extension on the page of all that is installed.
  String row(String name) =>
      rowStop(cloudTokenOf(name), group: '$_group-$_installed');
  String control(String name) => '${row(name)}.control';
  String says(String name) =>
      rowSays(tester, cloudTokenOf(name), group: '$_group-$_installed');

  Future<void> tap(String stop) async {
    final what = hubStop(stop);
    await tester.ensureVisible(what);
    await tester.pump();
    await tester.tap(what);
    await settle(tester);
  }

  /// Switches the system on or off by the hub's switch, from wherever the list
  /// stands, and comes back to the page.
  Future<void> flip() async {
    final page = _panes.page;
    _panes.show(null);
    await settle(tester);
    tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position
        .jumpTo(0);
    await tester.pump();
    await tap('$_group.switch');
    _panes.show(page);
    await settle(tester);
  }

  /// Switches it as an import does, under the page that shows.
  Future<void> turn({required bool on}) async {
    await ProviderScope.containerOf(tester.element(find.byType(HubPanes)))
        .read(preferencesProvider)
        .set(PrefKeys.cloudStreamEnabled, on);
    await settle(tester);
  }

  Future<void> say(String name, ExtensionWindow window) async {
    windows.say(cloudIdOf(name), window);
    await settle(tester);
  }

  /// The focus comes to the page of all that is installed.
  Future<void> enter() async {
    FocusEngine.of(tester.element(find.byType(RepositoryPage)))
        .requestEntry('$_group-$_installed');
    await settle(tester);
  }

  Future<void> leave() async {
    _panes.leave();
    await settle(tester);
  }

  /// Goes down with a remote until [stop] has the focus.
  Future<void> walkTo(String stop) async {
    for (var i = 0; i < 16 && focusedStopId() != stop; i++) {
      await press(tester, 'D');
    }
    expectFocus(stop);
  }
}

ShelfView _shelf() => shelfOf(
  installed: [
    installedOf('gear', name: 'Harbour', from: 'one'),
    installedOf('plain', name: 'Lantern', from: 'one'),
    installedOf('tools', name: 'Meadow', from: 'one'),
    installedOf(
      'old',
      name: 'Orbit',
      from: 'one',
      version: '12',
      offered: '13',
    ),
  ],
  repositories: [
    repositoryOf(
      'one',
      title: 'Nimbus',
      checkedAt: ago(const Duration(hours: 2)),
      items: [
        itemOf('gear', name: 'Harbour'),
        itemOf('plain', name: 'Lantern'),
        itemOf('tools', name: 'Meadow'),
        itemOf('old', name: 'Orbit', version: '13'),
        itemOf('new', name: 'Zephyr', isNew: true),
      ],
    ),
    repositoryOf(
      'two',
      title: 'Weather',
      checkedAt: ago(const Duration(hours: 2)),
      items: [itemOf('rain', name: 'Rain')],
    ),
  ],
);

/// The key of the row of [extension] on the page of the repository "one".
String _listed(String extension) =>
    '${tokenOf('one')}-${cloudTokenOf(extension)}';

/// The toasts on the screen; their card is nightfall's own.
final Finder _toasts = find.byWidgetPredicate(
  (widget) => widget.runtimeType.toString() == 'NfToastCard',
);

final _slow = faultOf(CatalogFaultCode.timeout);

void main() {
  setUpAll(loadAppTestFonts);

  group('its words', () {
    testWidgets('of a state that its repository gives, and of many '
        'providers', (tester) async {
      final page = _Cloud(
        tester,
        shelf: shelfOf(
          installed: [installedOf('gear', name: 'Harbour', from: 'one')],
          repositories: [
            repositoryOf(
              'one',
              checkedAt: ago(const Duration(hours: 1)),
              items: [
                itemOf('gear', name: 'Harbour'),
                itemOf('a', status: ShelfStatus.down),
                itemOf('b', status: ShelfStatus.slow),
                itemOf('c', status: ShelfStatus.beta),
              ],
            ),
          ],
        ),
      );
      page.side.contents.value = {
        cloudIdOf('gear'): const ExtensionContents(
          providers: ['Ash', 'Bay', 'Cove', 'Dune', 'Elm', 'Fern'],
        ),
      };
      await page.open(page: _installed, preset: FormFactorPreset.desktop);
      expect(page.says('gear'), contains('Ash, Bay, Cove, Dune and 2 more'));
      await page.open(page: 'one', preset: FormFactorPreset.desktop);
      for (final badge in ['DOWN', 'SLOW', 'BETA']) {
        expect(find.text(badge), findsOneWidget, reason: badge);
      }
    });

    testWidgets('of its Add form name the link it takes', (tester) async {
      final page = _Cloud(tester, shelf: shelfOf());
      await page.open();
      await page.tap('$_group.add');
      expect(find.text('Repository address or code'), findsOneWidget);
      expect(
        find.text(
          'Paste an address or a cloudstreamrepo:// link, or type a code.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('are of extensions, whose rows name the providers they bring', (
      tester,
    ) async {
      final page = _Cloud(tester);
      await page.open();
      expect(
        statusSays(tester, group: _group),
        startsWith('Extensions update automatically'),
      );
      expect(findSays(tester, group: _group), 'Search 6 extensions');
      expect(
        rowSays(tester, _installed, group: _group),
        'All installed | 4 extensions · 1 update available',
      );
      expect(find.textContaining('providers'), findsNothing);
      expect(tester.takeException(), isNull);
      await takePicture(tester, 'cloudstream-phone');
      await page.go(_installed);
      expect(page.says('gear'), contains('Alpha, Beta'));
      expect(page.says('tools'), contains('Adds repositories'));
      expect(find.textContaining('providers'), findsNothing);
      expect(tester.takeException(), isNull);
      await takePicture(tester, 'cloudstream-installed-phone');
    });

    testWidgets('of the first run, with the switch off as well', (
      tester,
    ) async {
      for (final isOn in [true, false]) {
        final page = _Cloud(tester, shelf: shelfOf());
        await page.open(isOn: isOn);
        expect(find.text('Add a repository to get extensions'), findsOneWidget);
        expect(hubStop('$_group.add'), findsOneWidget);
        expect(hubStop('$_group.switch'), findsOneWidget);
      }
    });

    testWidgets(
      'of a search that finds a provider, and one that finds nothing',
      (tester) async {
        final page = _Cloud(tester);
        await page.open();
        await typeInSearch(tester, 'beta', group: _group);
        await settle(tester);
        expect(
          hubStop(rowStop(cloudTokenOf('gear'), group: _group)),
          findsOneWidget,
        );
        expect(
          hubStop(rowStop(cloudTokenOf('plain'), group: _group)),
          findsNothing,
        );
        await typeInSearch(tester, 'zeta', group: _group);
        await settle(tester);
        expect(find.text('No extension matches “zeta”'), findsOneWidget);
      },
    );

    for (final (name, scale, locale) in [
      ('at 200 % text', 2.0, null),
      ('from the right to the left', 1.0, const Locale('ar')),
      ('in Hindi', 1.0, const Locale('hi')),
      ('in Kannada at 200 % text', 2.0, const Locale('kn')),
    ]) {
      testWidgets('fit $name, on or off, with every state of a window', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        for (final isOn in [true, false]) {
          final page = _Cloud(tester);
          await page.open(
            page: _installed,
            isOn: isOn,
            size: const Size(360, 800),
            textScale: scale,
            locale: locale,
          );
          await page.say(
            'gear',
            ExtensionWindowFailed(
              ExtensionWindowProblem.notOpened,
              fault: _slow,
            ),
          );
          await page.say(
            'plain',
            const ExtensionWindowOpening(ExtensionWindowKind.settings),
          );
          for (final onHub in [false, true]) {
            if (onHub) await page.go(null);
            await expectLater(
              tester,
              meetsGuideline(labeledTapTargetGuideline),
            );
            final scroll = tester
                .state<ScrollableState>(find.byType(Scrollable).first)
                .position;
            while (scroll.pixels < scroll.maxScrollExtent) {
              scroll.jumpTo(
                (scroll.pixels + 500).clamp(0, scroll.maxScrollExtent),
              );
              await tester.pump();
            }
            expect(tester.takeException(), isNull);
          }
        }
        handle.dispose();
      });
    }
  });

  group('while it is off', () {
    testWidgets(
      'a newer version says that it waits, in two lines and without a '
      'button',
      (tester) async {
        final page = _Cloud(tester);
        await page.open(page: _installed, isOn: false);
        expect(
          page.says('old'),
          contains('Version 13 is ready. It installs when CloudStream is on.'),
        );
        await page.flip();
        expect(page.says('old'), isNot(contains('It installs when')));
      },
    );

    testWidgets('and off with a window on its way or open: nothing holds the '
        'page, and the row is as it was', (tester) async {
      for (final window in const [
        ExtensionWindowOpening(ExtensionWindowKind.settings),
        ExtensionWindowOpen(ExtensionWindowKind.settings),
      ]) {
        final page = _Cloud(tester);
        await page.open(page: _installed);
        final before = page.says('gear');
        await page.tap(page.control('gear'));
        expect(page.windows.asked, hasLength(1));
        await page.say('gear', window);
        await page.turn(on: false);
        // The runtime lets go of it as it is switched off.
        await page.say(
          'gear',
          const ExtensionWindowFailed(
            ExtensionWindowProblem.notOpened,
            ended: ExtensionWindowEnd.unloaded,
          ),
        );
        expect(page.says('gear'), before);
        expect(_toasts, findsNothing);
        await page.turn(on: true);
        expect(page.says('gear'), before);
        expect(tester.takeException(), isNull);
      }
    });
  });

  group("an extension's own window", () {
    testWidgets('that is no longer there says so', (tester) async {
      final page = _Cloud(tester);
      await page.open(page: _installed);
      await page.tap(page.control('gear'));
      await page.say(
        'gear',
        const ExtensionWindowFailed(ExtensionWindowProblem.noWindow),
      );
      expect(page.says('gear'), contains('It has no settings window any more'));
    });

    testWidgets('opens by the gear, says so with a way to give it up, and what '
        'came of it', (tester) async {
      final page = _Cloud(tester);
      await page.open(page: _installed);
      final before = page.says('gear');
      await page.tap(page.control('gear'));
      expect(page.windows.asked, [
        (id: cloudIdOf('gear'), kind: ExtensionWindowKind.settings),
      ]);
      expect(page.says('gear'), contains('Opening settings…'));

      await page.tap(page.control('gear'));
      expect(page.windows.cancelled, [cloudIdOf('gear')]);
      expect(page.windows.asked, hasLength(1));
      expect(page.says('gear'), before);

      await page.tap(page.control('gear'));
      await page.say(
        'gear',
        const ExtensionWindowOpen(ExtensionWindowKind.settings),
      );
      expect(page.says('gear'), before);
      await page.say(
        'gear',
        const ExtensionWindowApplying(ExtensionWindowEnd.closed),
      );
      expect(page.says('gear'), contains('Applying settings…'));
      await page.say(
        'gear',
        const ExtensionWindowApplied(ExtensionWindowEnd.closed),
      );
      expect(page.says('gear'), contains('Settings applied'));
      expect(_toasts, findsNothing, reason: 'the row says it');
    });

    testWidgets("that can't be opened says why on the row; its own words are "
        "the detail's alone", (tester) async {
      final page = _Cloud(tester);
      await page.open(page: _installed);
      await page.tap(page.control('gear'));
      await page.say(
        'gear',
        ExtensionWindowFailed(
          ExtensionWindowProblem.notOpened,
          fault: _slow,
          words: 'no such view',
        ),
      );
      expect(page.says('gear'), contains("Its window couldn't be opened"));
      expect(page.says('gear'), isNot(contains('no such view')));
      await tester.longPress(hubStop(page.row('gear')));
      await settle(tester);
      expect(hubStop('menu.0'), findsOneWidget);
      expect(find.textContaining('no such view'), findsNothing);
      await tester.tapAt(const Offset(4, 4));
      await settle(tester);
      await page.tap(page.row('gear'));
      expect(find.textContaining('no such view'), findsOneWidget);
    });

    testWidgets('stays told while a check goes on with others', (tester) async {
      final page = _Cloud(tester);
      await page.open();
      await page.go(_installed);
      await page.tap('$_group-installed.check');
      final check = page.stage.pass;
      check.asked.onStep!(
        CatalogItemStep(
          id: cloudIdOf('gear'),
          name: 'Harbour',
          version: '2',
          state: CatalogItemState.updated,
        ),
      );
      check.checked(1, 3);
      await settle(tester);
      await page.tap(page.control('gear'));
      await page.say(
        'gear',
        ExtensionWindowFailed(ExtensionWindowProblem.notOpened, fault: _slow),
      );
      check.checked(2, 3);
      await settle(tester);
      expect(page.says('gear'), contains("Its window couldn't be opened"));
      check.end();
      await settle(tester);
    });

    testWidgets(
      'that is on its way stays so as the window gets another width',
      (tester) async {
        final page = _Cloud(tester);
        await page.open(page: _installed, size: const Size(1280, 800));
        await page.tap(page.control('gear'));
        for (final size in const [Size(600, 960), Size(1280, 800)]) {
          tester.view.physicalSize = size * tester.view.devicePixelRatio;
          await settle(tester);
          expect(page.windows.cancelled, isEmpty, reason: '$size');
          expect(page.says('gear'), contains('Opening settings…'));
        }
      },
    );

    testWidgets('that is on its way is given up as the person leaves', (
      tester,
    ) async {
      final page = _Cloud(tester);
      await page.open(page: _installed);
      await page.tap(page.control('gear'));
      await page.leave();
      expect(page.windows.cancelled, [cloudIdOf('gear')]);
      expect(_toasts, findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('that ends once nobody sees the rows is told by a toast', (
      tester,
    ) async {
      final page = _Cloud(tester);
      await page.open(page: _installed);
      await page.tap(page.control('gear'));
      await page.say(
        'gear',
        const ExtensionWindowOpen(ExtensionWindowKind.settings),
      );
      await page.leave();
      expect(page.windows.cancelled, isEmpty, reason: 'it stands');
      await page.say(
        'gear',
        const ExtensionWindowApplied(ExtensionWindowEnd.closed),
      );
      expect(_toasts, findsOneWidget);
      expect(find.text('Settings applied'), findsOneWidget);
      expect(find.text('Harbour'), findsWidgets);
      await tester.pump(const Duration(seconds: 6));
      await settle(tester);
    });

    testWidgets('and leaving to another page of this hub gives it up as well', (
      tester,
    ) async {
      final page = _Cloud(tester);
      await page.open(page: _installed);
      await page.tap(page.control('gear'));
      await page.go(null);
      expect(page.windows.cancelled, [cloudIdOf('gear')]);

      // From what a search found, to a repository.
      await typeInSearch(tester, 'harbour', group: _group);
      await settle(tester);
      await page.tap('${rowStop(cloudTokenOf('gear'), group: _group)}.control');
      expect(page.windows.asked, hasLength(2));
      expect(page.windows.cancelled, hasLength(1));
      await page.go('two');
      expect(page.windows.cancelled, [cloudIdOf('gear'), cloudIdOf('gear')]);
      expect(_toasts, findsNothing);
    });

    testWidgets('by a remote: the gear, Cancel in its place, and the focus '
        'stays', (tester) async {
      final page = _Cloud(tester);
      await page.open(page: _installed, preset: FormFactorPreset.tv);
      await page.enter();
      await page.walkTo(page.row('gear'));
      await press(tester, 'R');
      expectFocus(page.control('gear'));
      await press(tester, 'O');
      await settle(tester);
      expect(page.windows.asked, hasLength(1));
      expectFocus(page.control('gear'));
      await press(tester, 'O');
      await settle(tester);
      expect(page.windows.cancelled, hasLength(1));
      expectFocus(page.control('gear'));
    });
  });

  group('its detail', () {
    testWidgets('says before a removal what stays, and so does its '
        'repository', (tester) async {
      final page = _Cloud(tester);
      page.stage.catalog.onPlan = (_) async => CatalogRemoval(
        goes: [cloudIdOf('gear')],
        stays: [cloudIdOf('plain'), cloudIdOf('tools')],
      );
      await page.open(page: _installed, preset: FormFactorPreset.desktop);
      await page.tap(page.row('gear'));
      await page.tap('$_detail.remove');
      expect(find.text('Remove Harbour?'), findsOneWidget);
      expect(
        find.text(
          'Bookmarks from Harbour stay. '
          'The settings, passwords too, stay on this device.',
        ),
        findsOneWidget,
      );
      await page.tap('confirm.ok');
      expect(page.stage.catalog.uninstalled, [cloudIdOf('gear')]);

      await page.open(page: 'one', preset: FormFactorPreset.desktop);
      await page.tap('$_group-${tokenOf('one')}.options');
      await page.tap('menu.1');
      expect(
        find.text(
          'Removes the repository and the 1 extension installed from it. '
          'The settings, passwords too, stay on this device. '
          '2 extensions stay, but get no more updates.',
        ),
        findsOneWidget,
      );
    });

    testWidgets(
      'asks once, as it opens, and dims Settings until it closes when '
      'there are none',
      (tester) async {
        final page = _Cloud(tester);
        final id = cloudIdOf('old');
        final asked = Completer<void>();
        page.windows.onAsk = (_) => asked.future;
        await page.open(page: _installed);
        await page.tap(page.row('old'));
        expect(page.windows.questions, [id]);
        final settings = hubStop('$_detail.settings');
        expect(settings, findsOneWidget);
        final at = tester.getTopLeft(settings);

        page.side.hasWindow.value = {...page.side.hasWindow.value, id: false};
        asked.complete();
        await settle(tester);
        expect(tester.getTopLeft(settings), at);
        await tester.tap(settings, warnIfMissed: false);
        await settle(tester);
        expect(page.windows.asked, isEmpty);

        await tester.tapAt(const Offset(4, 4));
        await settle(tester);
        expect(settings, findsNothing);
        await page.tap(page.row('old'));
        expect(settings, findsNothing);
        expect(page.windows.questions, [id], reason: 'it is known by now');
      },
    );

    testWidgets(
      'keeps Settings when there are some, and the row gets its gear',
      (tester) async {
        final page = _Cloud(tester);
        final id = cloudIdOf('old');
        page.windows.onAsk = (_) async => page.side.hasWindow.value = {
          ...page.side.hasWindow.value,
          id: true,
        };
        await page.open(page: _installed);
        await page.tap(page.row('old'));
        await page.tap('$_detail.settings');
        expect(page.windows.asked, [
          (id: id, kind: ExtensionWindowKind.settings),
        ]);
      },
    );

    testWidgets('that closes gives the question up, and the next one asks '
        'again', (tester) async {
      final page = _Cloud(tester);
      final never = Completer<void>();
      page.windows.onAsk = (_) => never.future;
      await page.open(page: _installed);
      await page.tap(page.row('old'));
      expect(page.windows.scopes.single.isCancelled, isFalse);
      await tester.tapAt(const Offset(4, 4));
      await settle(tester);
      expect(page.windows.scopes.single.isCancelled, isTrue);
      await page.tap(page.row('old'));
      expect(page.windows.questions, hasLength(2));
      never.complete();
      await settle(tester);
    });

    testWidgets("asks nobody of one that can't answer", (tester) async {
      Future<int> asked({
        bool isOn = true,
        bool enabled = true,
        bool isFailing = false,
        bool isMissing = false,
        SafeStartDecision decision = SafeStartDecision.normal,
      }) async {
        final page = _Cloud(
          tester,
          shelf: shelfOf(
            installed: [
              installedOf(
                'x',
                from: 'one',
                enabled: enabled,
                filesMissing: isMissing,
                failure: isFailing
                    ? failureOf(
                        ExtensionFailureKinds.load,
                        CatalogFaultCode.loadFailed,
                      )
                    : null,
              ),
            ],
            repositories: [
              repositoryOf(
                'one',
                checkedAt: ago(const Duration(hours: 1)),
                items: [itemOf('x')],
              ),
            ],
          ),
        );
        await page.open(page: _installed, isOn: isOn, decision: decision);
        await page.tap(page.row('x'));
        expect(hubStop('$_detail.remove'), findsOneWidget);
        return page.windows.questions.length;
      }

      expect(await asked(), 1);
      expect(await asked(isOn: false), 0);
      expect(await asked(enabled: false), 0);
      expect(await asked(isFailing: true), 0);
      expect(await asked(isMissing: true), 0);
      expect(await asked(decision: hubSafeStart), 0);
    });

    testWidgets("has Support while there are messages, and what came of it", (
      tester,
    ) async {
      final page = _Cloud(tester);
      final id = cloudIdOf('plain');
      page.side.messages.value = {id: 2};
      await page.open(page: _installed);
      await page.tap(page.row('plain'));
      final support = hubStop('$_detail.support');
      expect(find.text('Support (2)'), findsOneWidget);
      await tester.tap(support);
      await settle(tester);
      expect(page.windows.asked, [
        (id: id, kind: ExtensionWindowKind.messages),
      ]);
      expect(find.text('Opening messages…'), findsWidgets);

      page.side.messages.value = const {};
      await page.say(
        'plain',
        const ExtensionWindowFailed(ExtensionWindowProblem.noMessages),
      );
      expect(find.text('No messages any more'), findsWidgets);
      expect(support, findsNothing);
    });

    testWidgets('has the last link it offered by its site alone, for a remote '
        'and for the keys, on or off, until another comes', (tester) async {
      const secret = 'k3y7q2m9x';
      for (final (preset, isOn) in [
        (FormFactorPreset.tv, true),
        (FormFactorPreset.desktop, false),
      ]) {
        final handle = tester.ensureSemantics();
        final page = _Cloud(tester);
        await page.open(page: _installed, preset: preset, isOn: isOn);
        final container = ProviderScope.containerOf(
          tester.element(find.byType(HubPanes)),
        );
        void offers(String address) => container
            .read(extensionLinksProvider.notifier)
            .offered(cloudIdOf('plain'), Uri.parse(address));
        offers('https://help.test/one?key=$secret');
        await settle(tester);
        await focusOn(tester, page.row('plain'), page: RepositoryPage);
        await press(tester, 'O');
        await settle(tester);
        expect(find.text('Open help.test'), findsOneWidget);
        offers('https://user:$secret@news.test:8443/two');
        await settle(tester);
        expect(find.textContaining('help.test'), findsNothing);
        expect(find.textContaining('news.test'), findsOneWidget);
        const stop = '$_detail.link';
        for (var i = 0; i < 8 && focusedStopId() != stop; i++) {
          await press(tester, 'D');
        }
        expectFocus(stop);
        final spoken = tester
            .binding
            .renderViews
            .first
            .owner!
            .semanticsOwner!
            .rootSemanticsNode!
            .toStringDeep();
        for (final text in [
          spoken,
          page.stage.log.join(),
          for (final element in find.byType(FocusStop).evaluate())
            (element.widget as FocusStop).id,
        ]) {
          expect(text.contains(secret) || text.contains('8443'), isFalse);
        }
        if (preset.isTv) {
          // A TV has no browser: its address stands in a panel of its own.
          await press(tester, 'O');
          await settle(tester);
          expect(find.textContaining('news.test'), findsWidgets);
          await press(tester, 'B');
          await settle(tester);
          expectFocus(stop);
        }
        handle.dispose();
      }
    });

    testWidgets('opens no other site than the one its menu names', (
      tester,
    ) async {
      final browser = BrowserProbe(tester);
      final page = _Cloud(tester);
      await page.open(page: _installed);
      final links = ProviderScope.containerOf(
        tester.element(find.byType(HubPanes)),
      ).read(extensionLinksProvider.notifier);
      for (final (next, opens) in [
        ('https://news.test/two', false),
        ('https://help.test/two', true),
      ]) {
        links.offered(cloudIdOf('plain'), Uri.parse('https://help.test/one'));
        await settle(tester);
        await tester.longPress(hubStop(page.row('plain')));
        await settle(tester);
        links.offered(cloudIdOf('plain'), Uri.parse(next));
        await settle(tester);
        await tester.tap(find.text('Open help.test'));
        await settle(tester);
        expect(browser.opened, [if (opens) Uri.parse(next)], reason: next);
      }
    });

    testWidgets('names what it brings and its package alone, never where it is '
        'from', (tester) async {
      final page = _Cloud(tester);
      await page.open(page: _installed);
      await page.tap(page.row('gear'));
      expect(find.text('gear'), findsOneWidget);
      expect(find.textContaining('Alpha, Beta'), findsWidgets);
      final slug = ExtensionIds.cloudStreamSlug(addressOf('one'));
      expect(find.textContaining(slug), findsNothing);
    });

    testWidgets('of one that is off starts on its switch, on a desktop', (
      tester,
    ) async {
      final page = _Cloud(
        tester,
        shelf: shelfOf(
          installed: [
            installedOf('gear', name: 'Harbour', from: 'one', enabled: false),
          ],
          repositories: [
            repositoryOf(
              'one',
              checkedAt: ago(const Duration(hours: 1)),
              items: [itemOf('gear', name: 'Harbour')],
            ),
          ],
        ),
      );
      await page.open(page: _installed, preset: FormFactorPreset.desktop);
      await focusOn(tester, page.row('gear'), page: RepositoryPage);
      await press(tester, 'O');
      await settle(tester);
      expect(hubStop('$_detail.settings'), findsOneWidget);
      expectFocus('$_detail.enabled');
    });

    testWidgets('by the keys, on a desktop, goes from button to button', (
      tester,
    ) async {
      final page = _Cloud(tester);
      page.side.messages.value = {cloudIdOf('gear'): 1};
      await page.open(page: _installed, preset: FormFactorPreset.desktop);
      await focusOn(tester, page.row('gear'), page: RepositoryPage);
      await press(tester, 'O');
      await settle(tester);
      final walked = <String?>{focusedStopId()};
      for (var i = 0; i < 8; i++) {
        await press(tester, 'D');
        walked.add(focusedStopId());
      }
      expect(
        walked,
        containsAll([
          '$_detail.settings',
          '$_detail.support',
          '$_detail.enabled',
          '$_detail.remove',
        ]),
      );
    });
  });

  group('one that does not load', () {
    ShelfView broken() => shelfOf(
      installed: [
        installedOf(
          'gear',
          name: 'Harbour',
          from: 'one',
          failure: failureOf(
            ExtensionFailureKinds.load,
            CatalogFaultCode.loadFailed,
            words: 'no main class',
          ),
        ),
      ],
      repositories: [
        repositoryOf(
          'one',
          checkedAt: ago(const Duration(hours: 1)),
          items: [itemOf('gear', name: 'Harbour')],
        ),
      ],
    );

    testWidgets('after its settings were saved says both, and keeps Retry', (
      tester,
    ) async {
      final page = _Cloud(tester, shelf: broken());
      page.side.runtime.register(cloudIdOf('gear'));
      await page.open(page: _installed);
      await page.say(
        'gear',
        ExtensionWindowFailed(
          ExtensionWindowProblem.notApplied,
          fault: faultOf(CatalogFaultCode.loadFailed),
          words: 'no main class',
        ),
      );
      expect(page.says('gear'), contains("Saved, but it doesn't load now"));
      expect(page.says('gear'), isNot(contains('no main class')));
      await page.tap(page.control('gear'));
      expect(page.side.runtime.starts, 1);
    });

    testWidgets('says our reason on its row and its own words in the detail, '
        'and is loaded afresh by Try again', (tester) async {
      final page = _Cloud(tester, shelf: broken());
      page.side.runtime.register(cloudIdOf('gear'));
      await page.open(page: _installed);
      expect(page.says('gear'), isNot(contains('no main class')));
      await page.tap(page.control('gear'));
      expect(page.side.runtime.starts, 1);
      await page.tap(page.control('gear'));
      expect(page.side.runtime.starts, 2, reason: 'no failure is remembered');
      expect(page.windows.questions, isEmpty);
      await page.tap(page.row('gear'));
      expect(find.textContaining('no main class'), findsOneWidget);
    });
  });

  testWidgets(
    'each thing that the dot counts has a way out, on the page of all '
    'that is installed or on the hub, and none while it is off',
    (tester) async {
      ShelfView shelf() => shelfOf(
        installed: [
          installedOf(
            'load',
            from: 'one',
            failure: failureOf(
              ExtensionFailureKinds.load,
              CatalogFaultCode.loadFailed,
              attempts: 2,
            ),
          ),
          installedOf(
            'update',
            from: 'one',
            failure: failureOf(
              ExtensionFailureKinds.update,
              CatalogFaultCode.serverError,
              attempts: 3,
            ),
          ),
          installedOf(
            'gone',
            from: 'one',
            filesMissing: true,
            failure: failureOf(
              ExtensionFailureKinds.load,
              CatalogFaultCode.filesMissing,
              attempts: 2,
            ),
          ),
        ],
        repositories: [
          repositoryOf(
            'one',
            checkedAt: ago(const Duration(hours: 1)),
            items: [
              for (final id in ['load', 'update', 'gone']) itemOf(id),
            ],
          ),
          repositoryOf(
            'two',
            checkedAt: ago(const Duration(hours: 1)),
            fault: faultOf(CatalogFaultCode.needsPerson, host: 'site.test'),
          ),
        ],
      );
      final page = _Cloud(tester, shelf: shelf());
      page.side.runtime.register(cloudIdOf('load'));
      page.stage.siteCheck('site.test', HostCheckState.needsPerson);
      final checks = hubChecksOf(
        page.stage.checks.checks,
        registered: () => const [],
      );
      expect(hubWaiting(cloudStreamed(shelf()), checks), 4);
      await page.open(page: _installed);
      final ways = [
        for (final name in ['load', 'update', 'gone']) page.control(name),
        '${rowStop(tokenOf('two'), group: _group)}.control',
      ];
      int done() =>
          page.side.runtime.starts +
          page.stage.catalog.installs.length +
          page.stage.checks.verifyCalls.length;
      for (final way in ways) {
        if (way == ways.last) await page.go(null);
        final before = done();
        await page.tap(way);
        expect(done(), before + 1, reason: way);
      }

      await page.flip();
      await page.go(_installed);
      final after = done();
      for (final way in ways.take(3)) {
        await tester.ensureVisible(hubStop(way));
        await tester.tap(hubStop(way), warnIfMissed: false);
        await settle(tester);
      }
      expect(done(), after);
    },
  );

  group("a repository's page", () {
    testWidgets('that an extension brought says so, there and on its row', (
      tester,
    ) async {
      final page = _Cloud(tester);
      await page.open(preset: FormFactorPreset.desktop);
      await tester.ensureVisible(
        hubStop(rowStop(tokenOf('two'), group: _group)),
      );
      await settle(tester);
      expect(
        rowSays(tester, tokenOf('two'), group: _group),
        contains('Added by Harbour'),
      );
      await page.tap(rowStop(tokenOf('two'), group: _group));
      expect(find.textContaining('Added by Harbour'), findsOneWidget);
    });

    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.desktop,
      FormFactorPreset.tv,
    ]) {
      testWidgets('installs all that it lists by one button on a '
          '${preset.name}, with Refresh ${preset.isTv ? 'beside it' : 'in its '
                    'menu'}', (tester) async {
        final page = _Cloud(
          tester,
          shelf: shelfOf(
            installed: [installedOf('gear', name: 'Harbour', from: 'one')],
            repositories: [
              repositoryOf(
                'one',
                checkedAt: ago(const Duration(hours: 1)),
                items: [
                  itemOf('gear', name: 'Harbour'),
                  itemOf('new', name: 'Zephyr'),
                  itemOf('rain', name: 'Rain'),
                ],
              ),
            ],
          ),
        );
        await page.open(page: 'one', preset: preset);
        final group = '$_group-${tokenOf('one')}';
        expect(find.text('Install all (2)'), findsOneWidget);
        await page.tap('$group.install-all');
        expect(
          [
            for (final one in page.stage.catalog.installs)
              (one.plugin, one.repositoryUrl),
          ],
          unorderedEquals([
            (cloudIdOf('new'), addressOf('one')),
            (cloudIdOf('rain'), addressOf('one')),
          ]),
        );

        if (preset.isTv) {
          expect(hubStop('$group.options'), findsNothing);
          await page.tap('$group.refresh');
        } else {
          expect(hubStop('$group.refresh'), findsNothing);
          await page.tap('$group.options');
          await page.tap('menu.0');
        }
        expect(page.stage.passes, hasLength(1));
        page.stage.pass.end();
        await settle(tester);
        expect(tester.takeException(), isNull);
      });
    }
  });

  testWidgets('a start without extensions adds, checks and installs nothing; '
      'what switches off and what takes away works, for that is the way back '
      'from one that breaks the app', (tester) async {
    final page = _Cloud(tester);
    await page.open(decision: hubSafeStart, preset: FormFactorPreset.desktop);
    expect(find.byType(NfInfoNote), findsOneWidget);
    for (final stop in ['$_group.add', '$_group.add-new', '$_group.check']) {
      expect(hubStop(stop), findsNothing, reason: stop);
    }
    final prefs = ProviderScope.containerOf(
      tester.element(find.byType(HubPanes)),
    ).read(preferencesProvider);
    for (final isOn in [false, true]) {
      await page.flip();
      expect(prefs.peek(PrefKeys.cloudStreamEnabled), isOn);
    }

    await page.go('one');
    final one = '$_group-${tokenOf('one')}';
    expect(hubStop('$one.${_listed('new')}.open'), findsOneWidget);
    for (final stop in [
      '$one.${_listed('new')}.open.control',
      '$one.install-all',
      '$one.refresh',
    ]) {
      expect(hubStop(stop), findsNothing, reason: stop);
    }

    await page.go(_installed);
    expect(find.byType(NfInfoNote), findsOneWidget);
    for (final name in ['gear', 'plain', 'old']) {
      expect(hubStop(page.row(name)), findsOneWidget, reason: name);
      expect(hubStop(page.control(name)), findsNothing, reason: name);
    }
    await page.tap(page.row('plain'));
    expect(hubStop('$_detail.settings'), findsNothing);
    await page.tap('$_detail.enabled');
    expect(page.stage.catalog.switched, [
      (plugin: cloudIdOf('plain'), enabled: false),
    ]);
    await page.tap('$_detail.remove');
    await page.tap('confirm.ok');
    expect(page.stage.catalog.uninstalled, [cloudIdOf('plain')]);
    await page.tap('$_detail.close');

    await page.go(null);
    await page.tap(rowStop(tokenOf('two'), group: _group));
    // All that its menu has is Remove.
    await page.tap('$_group-${tokenOf('two')}.options');
    expect(hubStop('menu.1'), findsNothing);
    await page.tap('menu.0');
    await page.tap('confirm.ok');
    expect(page.stage.catalog.removed, [addressOf('two')]);
    expect(page.stage.catalog.installs, isEmpty);
    expect(page.stage.passes, isEmpty);
  });

  testWidgets('one whose files are missing gets them by Retry from its own '
      'repository, or says why not; without that there is no Retry, and its '
      'switch and Remove work', (tester) async {
    final page = _Cloud(
      tester,
      shelf: shelfOf(
        installed: [
          installedOf(
            'gone',
            name: 'Harbour',
            from: 'one',
            filesMissing: true,
            failure: failureOf(
              ExtensionFailureKinds.install,
              CatalogFaultCode.filesMissing,
            ),
          ),
          installedOf(
            'lost',
            name: 'Lantern',
            filesMissing: true,
            listedNowhere: true,
            failure: failureOf(
              ExtensionFailureKinds.install,
              CatalogFaultCode.filesMissing,
            ),
          ),
        ],
        repositories: [
          repositoryOf(
            'one',
            checkedAt: ago(const Duration(hours: 2)),
            items: [itemOf('gone', name: 'Harbour')],
          ),
        ],
      ),
    );
    await page.open(page: _installed, preset: FormFactorPreset.desktop);
    for (final name in ['gone', 'lost']) {
      expect(page.says(name), contains('Its files are missing'), reason: name);
    }
    final catalog = page.stage.catalog
      ..onInstall = (_, _) async => throw const CatalogUnreachable(
        system: ExtensionSystem.cloudstream,
        subject: 'one.test',
        code: CatalogFaultCode.noConnection,
        host: 'one.test',
      );
    await page.tap(page.control('gone'));
    final asked = catalog.installs.single;
    expect(
      (asked.plugin, asked.repositoryUrl),
      (cloudIdOf('gone'), addressOf('one')),
    );
    // The row says what went wrong, and its detail why.
    expect(page.says('gone'), contains("Couldn't install"));
    expect(hubStop(page.control('gone')), findsOneWidget);
    await page.tap(page.row('gone'));
    expect(
      find.descendant(
        of: find.byType(ExtensionDetail),
        matching: find.textContaining("Couldn't connect to one.test"),
      ),
      findsOneWidget,
    );
    await page.tap('$_detail.close');

    expect(hubStop(page.control('lost')), findsNothing);
    await page.tap(page.row('lost'));
    expect(hubStop('$_detail.again'), findsNothing);
    await page.tap('$_detail.enabled');
    expect(catalog.switched, [(plugin: cloudIdOf('lost'), enabled: false)]);
    await page.tap('$_detail.remove');
    await page.tap('confirm.ok');
    expect(catalog.uninstalled, [cloudIdOf('lost')]);
    expect(catalog.installs, hasLength(1));
  });

  testWidgets('forty repositories and 1,200 extensions are built a screen at a '
      'time', (tester) async {
    final page = _Cloud(
      tester,
      shelf: shelfOf(
        installed: [
          for (var i = 0; i < 1200; i++)
            installedOf('e${'$i'.padLeft(4, '0')}', from: 'r${i % 40}'),
        ],
        repositories: [
          for (var i = 0; i < 40; i++)
            repositoryOf(
              'r$i',
              checkedAt: ago(const Duration(hours: 1)),
              items: [
                for (var one = i; one < 1200; one += 40)
                  itemOf('e${'$one'.padLeft(4, '0')}'),
              ],
            ),
        ],
      ),
    );
    await page.open();
    expect(find.byType(HubRowView).evaluate().length, inInclusiveRange(5, 16));
    expect(findSays(tester, group: _group), 'Search 1,200 extensions');
    await page.go(_installed);
    expect(find.byType(HubRowView).evaluate().length, inInclusiveRange(5, 16));
    expect(
      findSays(tester, group: '$_group-$_installed'),
      'Search 1,200 extensions',
    );
  });

  testWidgets("nobody's address is in a widget, a label, a stop, a log line or "
      'a toast, on the page, in a detail and on a repository', (tester) async {
    final handle = tester.ensureSemantics();
    final page = _Cloud(tester);
    page.side
      ..messages.value = {cloudIdOf('gear'): 1}
      ..windows.onAsk = (_) async => throw StateError(addressOf('one'));
    void expectNothing(String where) {
      final spoken = tester
          .binding
          .renderViews
          .first
          .owner!
          .semanticsOwner!
          .rootSemanticsNode!
          .toStringDeep();
      final stops = [
        for (final element in find.byType(FocusStop).evaluate())
          (element.widget as FocusStop).id,
      ].join('\n');
      // What a person sees, not the objects behind it: an id is one of those.
      final texts = [
        for (final element in find.byType(RichText).evaluate())
          (element.widget as RichText).text.toPlainText(),
      ].join('\n');
      for (final (what, text) in [
        ('the labels', spoken),
        ('the stops', stops),
        ('the texts', texts),
        ('the log', page.stage.log.join('\n')),
      ]) {
        for (final secret in [
          'k3y7q2m9x',
          'repo.json',
          ExtensionIds.cloudStreamSlug(addressOf('one')),
          ExtensionIds.cloudStreamSlug(addressOf('two')),
        ]) {
          expect(
            text.contains(secret),
            isFalse,
            reason: '$what $where hold ${secret.length} letters of it',
          );
        }
      }
    }

    await page.open();
    expectNothing('of the hub');
    await page.go(_installed);
    expectNothing('of the page');
    await page.tap(page.control('gear'));
    await page.say(
      'gear',
      ExtensionWindowFailed(ExtensionWindowProblem.notOpened, fault: _slow),
    );
    expectNothing('after a window');
    await page.tap(page.row('old'));
    expectNothing('of a detail that was asked in vain');
    await tester.tapAt(const Offset(4, 4));
    await settle(tester);
    await page.go(null);
    await page.tap(rowStop(tokenOf('two'), group: _group));
    expectNothing('of a repository');
    handle.dispose();
  });
}
