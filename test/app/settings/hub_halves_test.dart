// The extension pages on a computer, in the app's own Settings: the repositories
// with what is open beside them, where the window has room for both (owner, 26
// December 2026), and what stays as the window changes.
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_core/sky_core.dart' show DeviceFacts;
import 'package:sky_extensions/sky_extensions.dart' show ShelfView;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, focusedStopId, press;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/features/extensions/extensions.dart';
import 'package:skystream/features/extensions/presentation/hub_list.dart'
    show HubListPage;
import 'package:skystream/features/extensions/presentation/hub_results.dart';

import '../../features/extensions/domain/support/hub_shelf.dart';
import '../../features/extensions/support/extension_page_fakes.dart';
import '../../features/extensions/support/hub_fakes.dart' show HubStage;
import '../../features/extensions/support/hub_pump.dart'
    show
        focusOn,
        hubGroup,
        hubStop,
        installedGroup,
        installedRow,
        rowSays,
        rowStop;
import '../../features/extensions/support/repository_world.dart';
import '../../support/pump_router_app.dart';
import '../support/test_preferences.dart';

const Size _wide = Size(1280, 720), _narrow = Size(960, 640);

/// One pane.
const Size _single = Size(800, 720);

/// The windows of the program lead's list for point 6 that show Settings in two
/// panes, and whether the two halves have room beside each other there.
const _windows = <(Size, bool)>[
  (Size(1280, 720), true),
  (Size(1920, 1080), true),
  (Size(2560, 1440), true),
  (Size(3008, 1692), true),
  (Size(3840, 2160), true),
  (Size(2560, 1080), true),
  (Size(3440, 1440), true),
  (Size(3840, 1080), true),
  (Size(5120, 1440), true),
  (Size(1080, 1920), false),
];

String _nameOf(int at) => 'r${'$at'.padLeft(2, '0')}';

/// [count] repositories, the first with [items] extensions and the others with two
/// each; the first two of the first are installed, or none.
ShelfView _shelf({int count = 14, int items = 40, bool isInstalled = true}) =>
    shelfOf(
      installed: [
        if (isInstalled)
          for (final id in ['a000', 'a001']) installedOf(id, from: _nameOf(0)),
      ],
      repositories: [
        for (var i = 0; i < count; i++)
          repositoryOf(
            _nameOf(i),
            checkedAt: DateTime.now(),
            items: [
              if (i == 0)
                for (var j = 0; j < items; j++)
                  itemOf('a${'$j'.padLeft(3, '0')}')
              else
                for (var j = 0; j < 2; j++) itemOf('${_nameOf(i)}-$j'),
            ],
          ),
      ],
    );

final String _first = tokenOf(_nameOf(0)), _third = tokenOf(_nameOf(2));

void main() {
  final list = find.byType(ExtensionHubPage);
  final page = find.byType(RepositoryPage);
  String? openToken(WidgetTester tester) => page.evaluate().isEmpty
      ? null
      : tester.widget<RepositoryPage>(page).token;
  String under(RouterHarness app) =>
      '${app.router.routerDelegate.currentConfiguration.uri}';
  ScrollPosition scrollOf(WidgetTester tester, Finder half) => tester
      .state<ScrollableState>(
        find.descendant(of: half, matching: find.byType(Scrollable)).first,
      )
      .position;

  /// The number of the first extension that shows in the page.
  int topOf(WidgetTester tester) {
    final rows = find.descendant(
      of: page,
      matching: find.byType(NfExtensionRow),
    );
    final shown = [
      for (final (at, row) in tester.widgetList<NfExtensionRow>(rows).indexed)
        if (tester.getRect(rows.at(at)).bottom > tester.getRect(page).top)
          int.parse(row.name.substring(1)),
    ];
    return shown.reduce(math.min);
  }

  /// The number of the extension that has the focus.
  int? withFocus() {
    int? at;
    FocusManager.instance.primaryFocus?.context?.visitAncestorElements((one) {
      if (one.widget case NfExtensionRow(:final name)) {
        at = int.parse(name.substring(1));
      }
      return at == null;
    });
    return at;
  }

  /// Goes to the extension with the number [to] by the arrow itself.
  Future<void> walkTo(WidgetTester tester, int to) async {
    final stops = tester.widgetList<FocusStop>(
      find.descendant(of: page, matching: find.byType(FocusStop)),
    );
    await focusOn(
      tester,
      stops
          .firstWhere(
            (stop) =>
                stop.id.startsWith('$hubGroup-$_first.') &&
                stop.id.endsWith('.open'),
          )
          .id,
      page: RepositoryPage,
    );
    for (var i = 0; i < to + 10 && withFocus() != to; i++) {
      await press(tester, 'D');
    }
    await tester.pumpAndSettle();
    expect(withFocus(), to);
  }

  Future<void> resize(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size * tester.view.devicePixelRatio;
    await tester.pumpAndSettle();
  }

  /// Settings [at] a hub or a page of it, over [shelf], or over [stage], whose
  /// shelf a test can change.
  Future<RouterHarness> open(
    WidgetTester tester, {
    Size size = _wide,
    ShelfView? shelf,
    HubStage? stage,
    String at = 'skystream',
    TextDirection textDirection = TextDirection.ltr,
  }) async {
    final app = await pumpRouterApp(
      tester,
      preset: FormFactorPreset.desktop,
      textDirection: textDirection,
      location: '/settings?at=$at',
      overrides: stage == null
          ? pageOverrides(shelf: shelf ?? _shelf())
          : stage.overrides(
              await testPreferences(),
              facts: const DeviceFacts(
                isTv: false,
                isDesktopOs: true,
                osLowRamFlag: false,
                is32BitUserland: false,
                totalRamMb: 4000,
              ),
            ),
    );
    await resize(tester, size);
    return app;
  }

  testWidgets('has all that is installed beside the repositories at first, and '
      'then what was chosen', (tester) async {
    final app = await open(tester);
    expect(list, findsOneWidget);
    expect(openToken(tester), RepositoryPage.installed);
    expect(under(app), '/settings?at=skystream');
    expect(tester.getRect(page).left, greaterThan(tester.getRect(list).right));

    await tester.tap(hubStop(rowStop(_third)));
    await tester.pumpAndSettle();
    expect(list, findsOneWidget);
    expect(openToken(tester), _third);
    expect(under(app), '/settings?at=skystream/$_third');
    expect(hubStop(rowStop(_first)), findsOneWidget);

    await tester.tap(hubStop(installedRow));
    await tester.pumpAndSettle();
    expect(openToken(tester), RepositoryPage.installed);
    expect(tester.takeException(), isNull);
  });

  testWidgets('says in the list which one is open', (tester) async {
    await open(tester, at: 'skystream/$_third');
    bool? chosen(String stop) => tester
        .widget<NfExtensionRow>(
          find.ancestor(
            of: hubStop(stop),
            matching: find.byType(NfExtensionRow),
          ),
        )
        .chosen;
    expect(
      [
        for (final stop in [installedRow, rowStop(_first), rowStop(_third)])
          chosen(stop),
      ],
      [false, false, true],
    );
  });

  testWidgets('has the first repository there while nothing is installed', (
    tester,
  ) async {
    await open(tester, shelf: _shelf(isInstalled: false));
    expect(openToken(tester), _first);
    expect(hubStop(installedRow), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('is an invitation alone without a repository', (tester) async {
    await open(tester, shelf: shelfOf());
    expect(page, findsNothing);
    expect(find.byType(NfEmptyState), findsOneWidget);
    // Settings' two panes have the room, and nothing stands beside it.
    expect(tester.getRect(list).width, greaterThan(760));
    expect(tester.takeException(), isNull);
  });

  testWidgets("a TV's page stands at its top once its rows are there", (
    tester,
  ) async {
    await pumpRouterApp(
      tester,
      preset: FormFactorPreset.tv,
      location: '/settings?at=skystream',
      overrides: [
        ...pageOverrides(shelf: _shelf()),
        deviceFactsProvider.overrideWithValue(
          const DeviceFacts(
            isTv: true,
            isDesktopOs: false,
            osLowRamFlag: false,
            is32BitUserland: false,
            totalRamMb: 2000,
          ),
        ),
      ],
    );
    await tester.pumpAndSettle();
    expect(hubStop(rowStop(_first)), findsOneWidget);
    expect(scrollOf(tester, list).maxScrollExtent, greaterThan(0));
    expect(scrollOf(tester, list).pixels, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('both keep their place on the way through one pane, however far '
      'the window goes', (tester) async {
    await open(tester, at: 'skystream/$_first', shelf: _shelf(count: 40));
    scrollOf(tester, page).jumpTo(500);
    scrollOf(tester, list).jumpTo(300);
    await tester.pumpAndSettle();
    // One pane, then the sections with one page beside them, then both halves.
    // The same row can lie further up or down in another width: it is what stays,
    // and the offset once the first width is back.
    final row = topOf(tester);
    for (final size in [const Size(800, 720), _narrow, _wide]) {
      await resize(tester, size);
      expect(topOf(tester), row, reason: '$size');
    }
    expect(scrollOf(tester, page).pixels, moreOrLessEquals(500, epsilon: 1));
    expect(scrollOf(tester, list).pixels, moreOrLessEquals(300, epsilon: 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('both keep their place each time the window is dragged there and '
      'back', (tester) async {
    await open(tester, at: 'skystream/$_first', shelf: _shelf(count: 40));
    scrollOf(tester, page).jumpTo(500);
    scrollOf(tester, list).jumpTo(300);
    await tester.pumpAndSettle();
    // The field over the list scrolls too, and kept its own place as the list's:
    // the first way back was right, and the second one led to the top.
    for (var i = 0; i < 3; i++) {
      await resize(tester, _narrow);
      await resize(tester, _wide);
      expect(scrollOf(tester, page).pixels, 500, reason: 'way $i');
      expect(scrollOf(tester, list).pixels, 300, reason: 'way $i');
    }
  });

  testWidgets('the list keeps its place as another one is opened, and each '
      'opens at its top', (tester) async {
    await open(tester, at: 'skystream/$_first', shelf: _shelf(count: 40));
    scrollOf(tester, page).jumpTo(500);
    scrollOf(tester, list).jumpTo(300);
    await tester.pumpAndSettle();
    final row = rowStop(tokenOf(_nameOf(7)));
    await tester.tap(hubStop(row));
    await tester.pumpAndSettle();
    expect(openToken(tester), tokenOf(_nameOf(7)));
    expect(scrollOf(tester, list).pixels, 300);
    expect(scrollOf(tester, page).pixels, 0);
    scrollOf(tester, list).jumpTo(0);
    await tester.pumpAndSettle();
    await tester.tap(hubStop(rowStop(_first)));
    await tester.pumpAndSettle();
    expect(scrollOf(tester, page).pixels, 0);
  });

  group('a repository that comes in while the page is open', () {
    // The first is used, and the rest stand from A to Z under it.
    ShelfView shelfWith(Iterable<int> repositories) {
      final all = _shelf(count: 60);
      return shelfOf(
        installed: all.installed,
        repositories: [for (final at in repositories) all.repositories![at]],
      );
    }

    final odd = [0, for (var i = 1; i < 60; i += 2) i];
    double topOf(WidgetTester tester, int at) =>
        tester.getRect(hubStop(rowStop(tokenOf(_nameOf(at))))).top;

    testWidgets('leaves the row under the pointer where it is', (tester) async {
      final stage = HubStage(shelf: shelfWith(odd));
      await open(tester, stage: stage);
      scrollOf(tester, list).jumpTo(600);
      await tester.pumpAndSettle();
      final seen = [
        for (final at in odd.skip(1))
          if (hubStop(rowStop(tokenOf(_nameOf(at)))) case final row
              when row.evaluate().isNotEmpty &&
                  tester.getRect(list).contains(tester.getCenter(row)))
            at,
      ];
      final under = seen[seen.length ~/ 2];
      final pointer = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(pointer.removePointer);
      await pointer.addPointer(
        location: tester.getCenter(hubStop(rowStop(tokenOf(_nameOf(under))))),
      );
      await tester.pumpAndSettle();
      final top = topOf(tester, under);
      // One arrives above everything that is seen, and one between.
      stage.shelve(shelfWith([...odd, 2]..sort()));
      await tester.pumpAndSettle();
      expect(topOf(tester, under), moreOrLessEquals(top, epsilon: .5));
      stage.shelve(shelfWith([...odd, 2, under - 1]..sort()));
      await tester.pumpAndSettle();
      expect(topOf(tester, under), moreOrLessEquals(top, epsilon: .5));
      expect(hubStop(rowStop(tokenOf(_nameOf(under - 1)))), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('is seen at once in a list that stands at its top', (
      tester,
    ) async {
      final stage = HubStage(shelf: shelfWith(odd));
      await open(tester, stage: stage);
      expect(scrollOf(tester, list).pixels, 0);
      stage.shelve(shelfWith([...odd, 2]..sort()));
      await tester.pumpAndSettle();
      expect(scrollOf(tester, list).pixels, 0);
      expect(topOf(tester, 2), lessThan(topOf(tester, 3)));
      expect(tester.takeException(), isNull);
    });

    testWidgets('by "Add repository" is opened, and its row is in sight', (
      tester,
    ) async {
      final stage = HubStage(shelf: shelfWith(odd));
      await open(tester, stage: stage);
      expect(hubStop(rowStop(tokenOf(_nameOf(50)))), findsNothing);
      (tester.state(list) as HubListPage).goTo(tokenOf(_nameOf(50)));
      stage.shelve(shelfWith([...odd, 50]..sort()));
      await tester.pumpAndSettle();
      expect(openToken(tester), tokenOf(_nameOf(50)));
      final row = hubStop(rowStop(tokenOf(_nameOf(50))));
      expect(row, findsOneWidget);
      expect(tester.getRect(list).contains(tester.getCenter(row)), isTrue);
      expect(tester.takeException(), isNull);
    });
  });

  for (final (size, isBeside) in _windows) {
    testWidgets('fits a window of ${size.width.round()} x '
        '${size.height.round()}', (tester) async {
      for (final at in ['skystream', 'skystream/$_first']) {
        await open(tester, size: size, at: at);
        expect(tester.takeException(), isNull, reason: at);
        if (!isBeside) {
          expect(
            [list, page].where((one) => one.evaluate().isNotEmpty),
            hasLength(1),
            reason: at,
          );
          continue;
        }
        final left = tester.getRect(list), right = tester.getRect(page);
        expect(left.width, inInclusiveRange(272, 320), reason: at);
        expect(right.left - left.right, 16, reason: at);
        expect(right.width, greaterThan(left.width), reason: at);
        expect(right.right, lessThan(size.width), reason: at);
        // As wide as Settings lets a page be, however wide the window is.
        expect(right.right - left.left, lessThanOrEqualTo(1900), reason: at);
      }
    });
  }

  testWidgets('what is open, and where each half is scrolled to, stays as the '
      'window grows and shrinks', (tester) async {
    final app = await open(
      tester,
      at: 'skystream/$_first',
      shelf: _shelf(count: 40),
    );
    scrollOf(tester, page).jumpTo(400);
    scrollOf(tester, list).jumpTo(200);
    await tester.pumpAndSettle();

    final before = topOf(tester);
    expect(before, greaterThan(1));
    for (final size in const [
      Size(3440, 1440),
      Size(1920, 1080),
      _wide,
      _narrow,
      _wide,
      // From one half with one column to two with two, and back.
      _narrow,
      Size(1920, 1080),
      _narrow,
      _wide,
    ]) {
      await resize(tester, size);
      expect(openToken(tester), _first, reason: '$size');
      expect(under(app), '/settings?at=skystream/$_first', reason: '$size');
      // In two columns the same extensions stand half as far down: they are what
      // stays.
      expect(topOf(tester), before, reason: '$size');
      if (size != _narrow) {
        expect(scrollOf(tester, list).pixels, 200, reason: '$size');
      }
      expect(tester.takeException(), isNull, reason: '$size');
    }
  });

  group('the search', () {
    final results = find.byType(HubResults);
    Finder fieldIn(Finder half) =>
        find.descendant(of: half, matching: find.byType(EditableText));

    testWidgets('of the whole hub stands beside the repositories, and goes as '
        'one of them is opened', (tester) async {
      await open(tester);
      await tester.tap(hubStop('$hubGroup.find'));
      await tester.pumpAndSettle();
      expect(results, findsOneWidget);
      expect(page, findsNothing);
      expect(tester.testTextInput.isVisible, isTrue);
      await tester.enterText(fieldIn(results), 'a030');
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: results, matching: find.byType(NfExtensionRow)),
        findsOneWidget,
      );
      // The repositories are all there still.
      expect(hubStop(rowStop(_first)), findsOneWidget);
      expect(hubStop(rowStop(_third)), findsOneWidget);
      await tester.tap(hubStop(rowStop(_third)));
      await tester.pumpAndSettle();
      expect(results, findsNothing);
      expect(openToken(tester), _third);
      expect(tester.takeException(), isNull);
    });

    testWidgets('ends with its button, and what was open is back', (
      tester,
    ) async {
      await open(tester, at: 'skystream/$_third');
      for (var i = 0; i < 2; i++) {
        await tester.tap(hubStop('$hubGroup.find'));
        await tester.pumpAndSettle();
        expect(results, i == 0 ? findsOneWidget : findsNothing);
      }
      expect(openToken(tester), _third);
    });

    testWidgets('of the names stands over more than ten repositories, and '
        'leaves the other half alone', (tester) async {
      await open(tester, shelf: _shelf(count: 10));
      expect(fieldIn(list), findsNothing);
      await open(tester, shelf: _shelf(count: 11));
      expect(fieldIn(list), findsOneWidget);
      await tester.enterText(fieldIn(list), 'R02');
      await tester.pumpAndSettle();
      expect(hubStop(rowStop(_third)), findsOneWidget);
      expect(hubStop(rowStop(_first)), findsNothing);
      expect(openToken(tester), RepositoryPage.installed);
      await tester.enterText(fieldIn(list), 'none such');
      await tester.pumpAndSettle();
      expect(find.textContaining('none such'), findsWidgets);
      await tester.tap(
        find.descendant(of: list, matching: find.byType(NfButton)),
      );
      await tester.pumpAndSettle();
      expect(hubStop(rowStop(_first)), findsOneWidget);
      expect(tester.widget<EditableText>(fieldIn(list)).controller.text, '');
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'of the names is still there after a window that was too narrow '
      'for it',
      (tester) async {
        await open(tester);
        await tester.enterText(fieldIn(list), 'r02');
        await tester.pumpAndSettle();
        await resize(tester, _narrow);
        expect(hubStop(rowStop(_first)), findsOneWidget);
        await resize(tester, _wide);
        expect(
          tester.widget<EditableText>(fieldIn(list)).controller.text,
          'r02',
        );
        expect(hubStop(rowStop(_first)), findsNothing);
        expect(hubStop(rowStop(_third)), findsOneWidget);
      },
    );

    testWidgets('of the names says each time what it didn\'t find', (
      tester,
    ) async {
      await open(tester);
      for (final typed in ['none such', 'nor this']) {
        await tester.enterText(fieldIn(list), typed);
        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: list,
            matching: find.textContaining(typed, findRichText: true),
          ),
          findsWidgets,
          reason: typed,
        );
      }
    });

    testWidgets('that finds something else begins at its top', (tester) async {
      await open(tester);
      await tester.tap(hubStop('$hubGroup.find'));
      await tester.pumpAndSettle();
      await tester.enterText(fieldIn(results), 'a0');
      await tester.pumpAndSettle();
      scrollOf(tester, results).jumpTo(700);
      await tester.pumpAndSettle();
      await tester.enterText(fieldIn(results), 'a00');
      await tester.pumpAndSettle();
      expect(scrollOf(tester, results).pixels, 0);
      final rows = find.descendant(
        of: results,
        matching: find.byType(NfExtensionRow),
      );
      expect(
        tester.getRect(rows.first).top,
        greaterThan(tester.getRect(fieldIn(results)).bottom),
      );
    });

    testWidgets('stays as its last letter goes, also one that was there as the '
        'page came', (tester) async {
      await open(tester);
      await tester.tap(hubStop('$hubGroup.find'));
      await tester.pumpAndSettle();
      await tester.enterText(fieldIn(results), 'a030');
      await tester.pumpAndSettle();
      await tester.enterText(fieldIn(results), '');
      await tester.pumpAndSettle();
      expect(fieldIn(results), findsOneWidget);

      await tester.enterText(fieldIn(results), 'a030');
      await tester.pumpAndSettle();
      await resize(tester, _narrow);
      await tester.enterText(fieldIn(list), '');
      await tester.pumpAndSettle();
      expect(fieldIn(list), findsOneWidget);
    });

    testWidgets('goes on as the window grows and shrinks, and ends for both', (
      tester,
    ) async {
      await open(tester);
      String typedIn(Finder half) =>
          tester.widget<EditableText>(fieldIn(half)).controller.text;
      await tester.tap(hubStop('$hubGroup.find'));
      await tester.pumpAndSettle();
      await tester.enterText(fieldIn(results), 'a030');
      await tester.pumpAndSettle();
      for (var i = 0; i < 2; i++) {
        await resize(tester, _narrow);
        expect(results, findsNothing);
        expect(typedIn(list), 'a030');
        await resize(tester, _wide);
        expect(typedIn(results), 'a030');
      }
      await resize(tester, _narrow);
      await tester.tap(hubStop('$hubGroup.find'));
      await tester.pumpAndSettle();
      expect(fieldIn(list), findsNothing);
      await resize(tester, _wide);
      expect(results, findsNothing);
      expect(openToken(tester), RepositoryPage.installed);
      // And the other way round: ended beside the list, it is over in one page.
      await tester.tap(hubStop('$hubGroup.find'));
      await tester.pumpAndSettle();
      await tester.enterText(fieldIn(results), 'a030');
      await tester.pumpAndSettle();
      await resize(tester, _narrow);
      await resize(tester, _wide);
      await tester.tap(hubStop('$hubGroup.find'));
      await tester.pumpAndSettle();
      await resize(tester, _narrow);
      expect(fieldIn(list), findsNothing);
      expect(hubStop(rowStop(_first)), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('over a repository comes back as the window grows again', (
      tester,
    ) async {
      await open(tester, at: 'skystream/$_third');
      await tester.tap(hubStop('$hubGroup.find'));
      await tester.pumpAndSettle();
      await tester.enterText(fieldIn(results), 'r0');
      await tester.pumpAndSettle();
      await resize(tester, _narrow);
      expect(openToken(tester), _third);
      await resize(tester, _wide);
      expect(results, findsOneWidget);
      expect(
        tester.widget<EditableText>(fieldIn(results)).controller.text,
        'r0',
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('is not over a repository that was opened from it', (
      tester,
    ) async {
      await open(tester, size: _narrow);
      final last = tokenOf(_nameOf(13));
      await tester.tap(hubStop('$hubGroup.find'));
      await tester.pumpAndSettle();
      await tester.enterText(fieldIn(list), _nameOf(13));
      await tester.pumpAndSettle();
      await tester.tap(hubStop(rowStop(last)));
      await tester.pumpAndSettle();
      expect(openToken(tester), last);
      await resize(tester, _wide);
      expect(results, findsNothing);
      expect(openToken(tester), last);
      expect(tester.takeException(), isNull);
    });

    testWidgets('has "/": from the list its own, and else the whole hub\'s', (
      tester,
    ) async {
      await open(tester);
      bool isTyping(Finder half) =>
          fieldIn(half)
              .evaluate()
              .any((one) => (one.widget as EditableText).focusNode.hasFocus);
      await tester.sendKeyEvent(LogicalKeyboardKey.slash);
      await tester.pumpAndSettle();
      expect(results, findsOneWidget);
      expect(isTyping(results), isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await tester.tap(hubStop(rowStop(_first)));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.slash);
      await tester.pumpAndSettle();
      expect(results, findsNothing);
      expect(isTyping(list), isTrue);
    });
  });

  testWidgets('"Remove" does so also when the window became too narrow for the '
      'page under its menu', (tester) async {
    final world = RepositoryWorld({
      'one': ['ash'],
      'two': ['bay'],
    });
    await open(tester, stage: world.stage);
    // The first one, by itself: the person has opened nothing.
    final token = tokenOf('two');
    expect(openToken(tester), token);
    await tester.tap(hubStop('$hubGroup-$token.options'));
    await tester.pumpAndSettle();
    await resize(tester, _narrow);
    expect(page, findsNothing);
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(NfButton, 'Remove').last);
    await tester.pumpAndSettle();
    expect(world.stage.catalog.removed, [addressOf('two')]);
    expect(find.text('Removed Harbour'), findsOneWidget);
    // The list on the screen says so where it stood.
    expect(rowSays(tester, token), contains('Removed'));
    expect(tester.takeException(), isNull);
  });

  for (final (from, sizes) in const [
    // Another page takes the place of the narrow one.
    (_narrow, [Size(1920, 1080), _narrow, _wide, Size(3440, 1440), _narrow]),
    // The page stays, and has its rows in two columns.
    (_wide, [Size(1920, 1080), _wide, Size(3440, 1440), _narrow]),
    (Size(1920, 1080), [_wide, Size(1920, 1080), _narrow]),
    // One pane: Settings' own list goes and comes too.
    (_single, [_wide, _single, _narrow, _single, Size(1920, 1080), _single]),
    (_wide, [_single, _wide]),
  ]) {
    testWidgets('who goes by keys stays on the extension with the focus as the '
        'window goes from ${from.width.round()} dp to another width in one '
        'jump', (tester) async {
      await open(
        tester,
        at: 'skystream/$_first',
        size: from,
        shelf: _shelf(items: 100),
      );
      // Of two beside each other Down stays with the first.
      await walkTo(tester, 70);
      for (final size in sizes) {
        final before = topOf(tester);
        await resize(tester, size);
        expect(withFocus(), 70, reason: '$size');
        final half = tester.getRect(page);
        final row = tester.getRect(
          find.byWidgetPredicate(
            (one) => one is NfExtensionRow && one.name.endsWith('070'),
          ),
        );
        expect(row.top, greaterThanOrEqualTo(half.top), reason: '$size');
        expect(row.bottom, lessThanOrEqualTo(half.bottom), reason: '$size');
        // It shows where the page stood, so the page stays there.
        if (from == _narrow && size == sizes.first) {
          expect(topOf(tester), before - before % 2, reason: '$size');
        }
        expect(tester.takeException(), isNull, reason: '$size');
      }
    });
  }

  testWidgets(
    'who goes by keys stays on a repository in the list as Settings\' '
    'own list goes and comes',
    (tester) async {
      await open(tester, size: _single);
      await focusOn(tester, rowStop(_third));
      for (final size in const [_wide, _single, _narrow, _single]) {
        await resize(tester, size);
        expect(focusedStopId(), rowStop(_third), reason: '$size');
      }
    },
  );

  testWidgets('who goes by keys in the list beside a repository is in the '
      'repository where the window has room for that alone', (tester) async {
    final app = await open(tester, at: 'skystream/$_first');
    await focusOn(tester, rowStop(_third));
    await resize(tester, _single);
    expect(under(app), '/settings/skystream/$_first');
    expect(focusedStopId(), startsWith('$hubGroup-$_first.'));
    await resize(tester, _wide);
    expect(focusedStopId(), startsWith('$hubGroup-$_first.'));
  });

  testWidgets('who has gone on with the wheel stays on what shows, and not on '
      'the extension with the focus', (tester) async {
    await open(tester, at: 'skystream/$_first', size: _narrow);
    await walkTo(tester, 6);
    final wheel = TestPointer(7, PointerDeviceKind.mouse)
      ..hover(tester.getCenter(page));
    Future<void> turn(double by) async {
      await tester.sendEventToBinding(wheel.scroll(Offset(0, by)));
      await tester.pumpAndSettle();
    }

    await turn(400);
    await turn(360);
    // The first of two that stand beside each other in two columns.
    while (topOf(tester).isOdd) {
      await turn(20);
    }
    // Not so far that two columns end before it.
    final before = topOf(tester);
    expect(before, inInclusiveRange(8, 16));
    for (final size in const [Size(1920, 1080), _narrow]) {
      await resize(tester, size);
      expect(topOf(tester), before, reason: '$size');
    }
  });

  testWidgets('the arrows walk each half, and go over to the other', (
    tester,
  ) async {
    await open(tester, at: 'skystream/$_third');
    String? focus() {
      String? id;
      FocusManager.instance.primaryFocus?.context?.visitAncestorElements((one) {
        if (one.widget case FocusStop(id: final stop)) id = stop;
        return id == null;
      });
      return id;
    }

    await focusOn(tester, rowStop(_third));
    await press(tester, 'D');
    await tester.pumpAndSettle();
    expect(focus(), rowStop(tokenOf(_nameOf(3))));
    await press(tester, 'R');
    await tester.pumpAndSettle();
    expect(focus(), startsWith('$hubGroup-$_third.'));
    await press(tester, 'D');
    await press(tester, 'D');
    await tester.pumpAndSettle();
    expect(focus(), startsWith('$hubGroup-$_third.'));
    // Back to the row that was left, however far the other half has gone.
    for (var i = 0; i < 4 && !focus()!.endsWith('.open'); i++) {
      await press(tester, 'L');
    }
    await press(tester, 'L');
    await tester.pumpAndSettle();
    expect(focus(), rowStop(tokenOf(_nameOf(3))));
    // And from there to the list of the sections.
    await press(tester, 'L');
    await tester.pumpAndSettle();
    expect(focus(), 'settings-list.skystream');
    expect(tester.takeException(), isNull);
  });

  testWidgets('a key opens a repository, and goes on in it', (tester) async {
    await open(tester);
    await tester.tap(hubStop(rowStop(_first)));
    await tester.pumpAndSettle();
    await press(tester, 'D');
    await press(tester, 'O');
    await tester.pumpAndSettle();
    expect(openToken(tester), tokenOf(_nameOf(1)));
    final focus = FocusManager.instance.primaryFocus!.context!;
    expect(
      find.descendant(of: page, matching: find.byWidget(focus.widget)),
      findsWidgets,
    );
  });

  group('the header', () {
    testWidgets('has the switch, the search, the check and "Add repository"', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await open(tester, at: 'cloudstream');
      const group = 'settings-cloudstream';
      for (final stop in ['switch', 'find', 'check', 'add-new']) {
        expect(hubStop('$group.$stop'), findsOneWidget, reason: stop);
      }
      expect(find.widgetWithText(NfButton, 'Add repository'), findsOneWidget);
      // It says what it switches: a screen reader may come to it by itself.
      expect(
        tester.getSemantics(hubStop('$group.switch')).label,
        contains('CloudStream'),
      );
      semantics.dispose();
    });

    testWidgets('keeps them in a window that has no room for the halves', (
      tester,
    ) async {
      await open(tester, size: _narrow);
      expect(hubStop('$hubGroup.add-new'), findsOneWidget);
      expect(hubStop('$hubGroup.find'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('on a large monitor', () {
    const large = Size(1920, 1080);
    String rowAt(int at) => rowStop(
      listedKey(_nameOf(0), 'a${'$at'.padLeft(3, '0')}'),
      group: '$hubGroup-$_first',
    );

    testWidgets('the extensions stand in two columns, and in one again in a '
        'smaller window', (tester) async {
      await open(tester, size: large, at: 'skystream/$_first');
      Rect of(int at) => tester.getRect(hubStop(rowAt(at)));
      expect(of(3).top, of(2).top);
      expect(of(3).left, greaterThan(of(2).right));
      expect(of(4).top, greaterThan(of(2).bottom));
      expect(of(4).left, of(2).left);
      await resize(tester, _wide);
      expect(of(3).top, greaterThan(of(2).bottom));
      expect(of(3).left, of(2).left);
      expect(tester.takeException(), isNull);
    });

    /// Presses [keys], and says where the focus is then.
    Future<String?> go(WidgetTester tester, String keys) async {
      await press(tester, keys);
      await tester.pumpAndSettle();
      String? id;
      FocusManager.instance.primaryFocus?.context?.visitAncestorElements((one) {
        if (one.widget case FocusStop(id: final stop)) id = stop;
        return id == null;
      });
      return id;
    }

    Future<void> focusRow(WidgetTester tester, int at) async {
      FocusEngine.of(tester.element(page))
          .focusStop(FocusMemory.routeKeyOf(tester.element(page)), rowAt(at));
      await tester.pumpAndSettle();
    }

    testWidgets('Down keeps to the column, and Right goes over to the row '
        'beside', (tester) async {
      await open(tester, size: large, at: 'skystream/$_first');
      await tester.tap(hubStop(rowStop(_first)));
      await tester.pumpAndSettle();
      await focusRow(tester, 2);
      expect(await go(tester, 'D'), rowAt(4));
      expect(await go(tester, 'R'), '${rowAt(4)}.control');
      expect(await go(tester, 'R'), rowAt(5));
      expect(await go(tester, 'D'), rowAt(7));
      expect(await go(tester, 'U'), rowAt(5));
      expect(await go(tester, 'L'), rowAt(4));
    });

    testWidgets('in Arabic the first stands at the right, and Left goes over '
        'to the second', (tester) async {
      await open(
        tester,
        size: const Size(2560, 1440),
        at: 'skystream/$_first',
        textDirection: TextDirection.rtl,
      );
      await tester.tap(hubStop(rowStop(_first)));
      await tester.pumpAndSettle();
      Rect of(int at) => tester.getRect(hubStop(rowAt(at)));
      final whole = tester.getRect(page);
      expect(tester.getRect(list).left, greaterThan(whole.left));
      for (final at in [0, 2, 4]) {
        expect(of(at).left, greaterThan(whole.center.dx), reason: '$at');
        expect(of(at + 1).right, lessThan(whole.center.dx), reason: '$at');
        expect(of(at + 1).top, of(at).top, reason: '$at');
      }
      await focusRow(tester, 2);
      expect(await go(tester, 'D'), rowAt(4));
      expect(await go(tester, 'L'), '${rowAt(4)}.control');
      expect(await go(tester, 'L'), rowAt(5));
      expect(await go(tester, 'D'), rowAt(7));
      expect(await go(tester, 'U'), rowAt(5));
      expect(await go(tester, 'R'), rowAt(4));
      expect(tester.takeException(), isNull);
    });

    testWidgets('its end is where its last pair ends', (tester) async {
      await open(tester, size: large, at: 'skystream/$_first');
      final position = scrollOf(tester, page);
      final before = position.maxScrollExtent;
      position.jumpTo(before);
      await tester.pumpAndSettle();
      expect(position.maxScrollExtent, before);
      expect(hubStop(rowAt(39)), findsOneWidget);
      expect(
        tester.getRect(hubStop(rowAt(39))).bottom,
        lessThanOrEqualTo(tester.getRect(page).bottom),
      );
    });
  });

  testWidgets('one that is gone gives its half to what is there', (
    tester,
  ) async {
    // Nothing is installed any more, and the page of it has nothing to show.
    final app = await open(
      tester,
      at: 'skystream/${RepositoryPage.installed}',
      shelf: _shelf(isInstalled: false),
    );
    expect(under(app), '/settings?at=skystream');
    expect(openToken(tester), _first);
    expect(tester.takeException(), isNull);
  });

  testWidgets('its groups have the names that Settings goes to', (
    tester,
  ) async {
    await open(tester);
    Finder group(String id) => find.byWidgetPredicate(
      (widget) => widget is FocusGroup && widget.id == id,
    );
    expect(group('$hubGroup.list'), findsOneWidget);
    expect(group(installedGroup), findsOneWidget);
    await tester.tap(hubStop(rowStop(_third)));
    await tester.pumpAndSettle();
    expect(group('$hubGroup-$_third'), findsOneWidget);
  });
}
