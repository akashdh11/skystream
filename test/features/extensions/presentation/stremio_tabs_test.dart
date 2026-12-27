// Stremio's page in the app's own Settings, at the window's own size (the owner's
// word of 26 December 2026, point 5): its two tabs, what stands in the header, and
// the add-ons under them, also as the window is drawn to another shape. What the
// tabs hold is `stremio_page_test.dart`'s.
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_core/sky_core.dart' show SettingsPage;
import 'package:sky_extensions/sky_extensions.dart'
    show CatalogFaultCode, StremioDirectoryFailed, StremioDirectoryOffline;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, MaterialUiFinders, expectFocus, focusedStopId;
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/features/extensions/domain/stremio_rows.dart'
    show StremioTab;
import 'package:skystream/features/extensions/extensions.dart';
import 'package:skystream/features/extensions/presentation/stremio_lines.dart';

import '../../../app/support/test_preferences.dart' show testPreferences;
import '../../../support/app_golden.dart' show loadAppTestFonts;
import '../../../support/pump_router_app.dart';
import '../domain/support/hub_shelf.dart' show faultOf;
import '../support/hub_fakes.dart' show nothingIsInstalled;
import '../support/hub_pump.dart' show hubStop;
import '../support/hub_remote.dart' show HubRemote;
import '../support/stremio_stage.dart';

const _check = '$stremioGroup.check';
const _add = '$stremioGroup.add';
const _search = '$stremioGroup.search';
const _addFirst = '$stremioGroup.${StremioLine.addFirst}';
const _mine = '$stremioTabs.addons', _discover = '$stremioTabs.discover';

/// The shapes a window can have, from the least to a very wide one, and one
/// standing on its side.
const _windows = [
  Size(800, 600),
  Size(1280, 720),
  Size(1080, 1920),
  Size(1920, 1080),
  Size(2560, 1080),
  Size(3008, 1692),
  Size(3840, 1080),
  Size(5120, 1440),
];

Future<RouterHarness> _open(
  WidgetTester tester,
  StremioStage stage, {
  Size size = const Size(1440, 900),
  FormFactorPreset preset = FormFactorPreset.desktop,
  double textScale = 1,
  TextDirection direction = TextDirection.ltr,
  List<Override> more = const [],
}) async {
  if (textScale != 1) {
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }
  final app = await pumpRouterApp(
    tester,
    preset: preset,
    location: '/settings/stremio',
    textDirection: direction,
    overrides: [
      ...stage.hub.overrides(await testPreferences()),
      ...stage.more,
      ...more,
    ],
  );
  if (preset == FormFactorPreset.desktop) await _draw(tester, size);
  await tester.pumpAndSettle();
  return app;
}

/// Draws the window to [size].
Future<void> _draw(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size * tester.view.devicePixelRatio;
  await tester.pumpAndSettle();
}

Future<void> _press(WidgetTester tester, String stop) async {
  await tester.tap(hubStop(stop));
  await tester.pumpAndSettle();
}

Future<void> _key(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await tester.pumpAndSettle();
}

ScrollPosition _scroll(WidgetTester tester) => tester
    .state<ScrollableState>(
      find
          .descendant(
            of: find.byType(StremioPage),
            matching: find.byWidgetPredicate(
              (it) => it is Scrollable && it.axis == Axis.vertical,
            ),
          )
          .first,
    )
    .position;

StremioStage _many({int addons = 3, int listed = 60}) =>
    StremioStage(addons: manyAddons(addons, prefix: 'Mine'))
      ..lists(manyAddons(listed));

void main() {
  setUpAll(loadAppTestFonts);

  group('the add-ons', () {
    for (final direction in TextDirection.values) {
      testWidgets('fill the column that the tabs and the header stand over: '
          '${direction.name}', (tester) async {
        await _open(tester, _many(), direction: direction);
        final own = manyAddons(3, prefix: 'Mine');
        for (final size in _windows.where((one) => one.width >= 1280)) {
          await _draw(tester, size);
          final isLtr = direction == TextDirection.ltr;
          double start(Rect box) => isLtr ? box.left : size.width - box.right;
          double end(Rect box) => isLtr ? box.right : size.width - box.left;
          final row = tester.getRect(hubStop(own.first.stop));
          final add = tester.getRect(hubStop(_add));
          final tab = tester.getRect(hubStop(_mine));
          final why = '$size: $row, $add';
          expect(row.width, greaterThan(500), reason: why);
          expect(add.bottom, lessThan(tab.top), reason: why);
          expect(tab.bottom, lessThan(row.top), reason: why);
          // The row lies in its card, which starts where the tabs do and ends
          // where the page's last button does.
          expect(start(row) - start(tab), inInclusiveRange(0, 8), reason: why);
          expect(end(add) - end(row), inInclusiveRange(0, 8), reason: why);
          expect(end(add), lessThanOrEqualTo(size.width - 48), reason: why);
          expect(end(add) - start(tab), lessThanOrEqualTo(1900), reason: why);
          expect(tester.takeException(), isNull, reason: why);
        }
      });
    }

    testWidgets('stay where they are as the window is drawn to another shape', (
      tester,
    ) async {
      final own = manyAddons(40, prefix: 'Mine');
      await _open(tester, _many(addons: 40), size: const Size(1440, 700));
      _scroll(tester).jumpTo(1000);
      await tester.pumpAndSettle();
      final seen = own
          .firstWhere(
            (one) =>
                hubStop(one.stop).evaluate().isNotEmpty &&
                tester.getRect(hubStop(one.stop)).top > 300,
          )
          .stop;
      final at = tester.getRect(hubStop(seen)).top;
      for (final width in [1100.0, 900.0, 800.0, 1100.0, 3440.0, 1440.0]) {
        await _draw(tester, Size(width, 700));
        final there = [
          for (final one in own)
            if (hubStop(one.stop).evaluate().isNotEmpty) one.name,
        ];
        expect(
          hubStop(seen),
          findsOneWidget,
          reason: '$width: at ${_scroll(tester).pixels}, there are $there',
        );
        expect(
          tester.getRect(hubStop(seen)).top,
          closeTo(at, 200),
          reason: '$width',
        );
      }
    });

    testWidgets(
      'the arrows go to a switch and back, and up to the tabs, and Tab '
      'goes down one after the other',
      (tester) async {
        final own = manyAddons(3, prefix: 'Mine');
        await _open(tester, _many());
        final page = tester.element(find.byType(StremioPage));
        InputModalityScope.revealFocus(page);
        FocusEngine.of(page)
            .focusStop(FocusMemory.routeKeyOf(page), own[1].stop);
        await tester.pumpAndSettle();
        for (final (key, to) in [
          (LogicalKeyboardKey.arrowRight, '${own[1].stop}.toggle'),
          // Nothing stands beside them.
          (LogicalKeyboardKey.arrowRight, '${own[1].stop}.toggle'),
          (LogicalKeyboardKey.arrowLeft, own[1].stop),
          (LogicalKeyboardKey.arrowUp, own[0].stop),
          (LogicalKeyboardKey.arrowUp, _mine),
        ]) {
          await _key(tester, key);
          expect(focusedStopId(), to, reason: key.keyLabel);
        }
        final passed = <String>[];
        for (var i = 0; i < 8; i++) {
          await _key(tester, LogicalKeyboardKey.tab);
          passed.add(focusedStopId() ?? 'nothing');
          if (passed.last == '${own.last.stop}.toggle') break;
        }
        expect(passed, [
          for (final one in own) ...[one.stop, '${one.stop}.toggle'],
        ]);
      },
    );
  });

  group('the header', () {
    testWidgets(
      'has "Check for updates" and "Add add-on" at its end, on a phone '
      'both as signs with their words for a screen reader',
      (tester) async {
        await _open(tester, _many());
        expect(find.widgetWithText(NfButton, 'Add add-on'), findsOneWidget);
        expect(find.byMaterialTooltip('Check for updates'), findsOneWidget);
        expect(
          tester.getRect(hubStop(_check)).right,
          lessThan(tester.getRect(hubStop(_add)).left),
        );
      },
    );

    for (final preset in [
      FormFactorPreset.desktop,
      FormFactorPreset.phonePortrait,
    ]) {
      testWidgets(
        'has no empty strip under it while nothing is installed, on a '
        '${preset.name}',
        (tester) async {
          double gap() =>
              tester.getRect(hubStop(_mine)).top -
              tester.getRect(find.byType(NfPageHeader)).bottom;
          await _open(
            tester,
            StremioStage()..lists(manyAddons(9)),
            preset: preset,
          );
          expect(gap(), lessThan(24));
          await _press(tester, _discover);
          expect(gap(), lessThan(24));
        },
      );

      // The owner's word of 27 December 2026: the strip stood there while the page
      // came, and then everything went up.
      testWidgets('and its tabs stand from the first frame on where they stay, '
          'where the app knows already that nothing is installed, on a '
          '${preset.name}', (tester) async {
        final stage = StremioStage(addons: null);
        await _open(tester, stage, preset: preset, more: [nothingIsInstalled]);
        List<Rect> stand() => [
          for (final stop in [_mine, _discover, _addFirst])
            tester.getRect(hubStop(stop)),
        ];
        final before = stand();
        expect(hubStop(_check), findsNothing);

        stage.put(const []);
        await tester.pumpAndSettle();
        expect(stand(), before);
        expect(hubStop(_check), findsNothing);
      });
    }

    testWidgets('on a phone', (tester) async {
      await _open(tester, _many(), preset: FormFactorPreset.phonePortrait);
      expect(find.widgetWithText(NfButton, 'Add add-on'), findsNothing);
      for (final (stop, words) in [
        (_check, 'Check for updates'),
        (_add, 'Add add-on'),
      ]) {
        expect(
          find.descendant(
            of: hubStop(stop),
            matching: find.byMaterialTooltip(words),
          ),
          findsOneWidget,
        );
      }
      await _press(tester, _add);
      expect(hubStop('form.address'), findsOneWidget);
    });

    testWidgets('adds and checks, whichever tab is open', (tester) async {
      final stage = _many();
      await _open(tester, stage);
      await _press(tester, _discover);
      final asked = stage.asks.length;
      await tester.tap(hubStop(_check));
      await tester.pump();
      expect(stage.asks.length, asked + 1);
      expect(stage.asks.last.refresh, isTrue);
      stage.hub.pass.end();
      await tester.pumpAndSettle();
      const reef = StagedAddon('Reef');
      stage.known.add(reef);
      await _press(tester, _add);
      await tester.enterText(
        find.descendant(
          of: hubStop('form.address'),
          matching: find.byType(EditableText),
        ),
        reef.url,
      );
      await tester.pumpAndSettle();
      await _press(tester, 'form.add');
      // The add-on stands in the first tab, which opens at it.
      expect(stremioStateOf(tester).tab, StremioTab.addons);
      expect(hubStop(reef.stop), findsOneWidget);
    });
  });

  group('the tabs', () {
    testWidgets('each begins at its top, and has the search where it looks '
        'through many', (tester) async {
      await _open(tester, _many(addons: 40));
      expect(hubStop(_search), findsOneWidget);
      _scroll(tester).jumpTo(900);
      await tester.pumpAndSettle();
      _scroll(tester).jumpTo(0);
      await tester.pumpAndSettle();
      await _press(tester, _discover);
      expect(_scroll(tester).pixels, 0);
      expect(hubStop(const StagedAddon.cinemeta().entryStop), findsOneWidget);
      await _press(tester, _mine);
      expect(_scroll(tester).pixels, 0);
      expect(
        hubStop(manyAddons(1, prefix: 'Mine').single.stop),
        findsOneWidget,
      );
    });

    testWidgets('a few add-ons have no search over them', (tester) async {
      await _open(tester, _many());
      expect(hubStop(_search), findsNothing);
      await _press(tester, _discover);
      expect(hubStop(_search), findsOneWidget);
    });

    testWidgets('the open one is open still after another page, and "Manage '
        'add-ons" leads to the add-ons all the same', (tester) async {
      final app = await _open(tester, _many());
      await _press(tester, _discover);
      app.router.go('/settings?at=nuvio');
      await tester.pumpAndSettle();
      expect(find.byType(StremioPage), findsNothing);
      app.router.go('/settings?at=stremio');
      await tester.pumpAndSettle();
      expect(stremioStateOf(tester).tab, StremioTab.discover);
      final navigator = app.container.read(appNavigatorProvider);
      for (final (page, tab) in [
        (SettingsPage.stremio, StremioTab.addons),
        (SettingsPage.stremioDiscover, StremioTab.discover),
      ]) {
        navigator.openSettings(page);
        await tester.pumpAndSettle();
        expect(stremioStateOf(tester).tab, tab, reason: page.name);
      }
    });

    testWidgets('a key opens the other, and the focus stays on it', (
      tester,
    ) async {
      await _open(tester, _many());
      final page = tester.element(find.byType(StremioPage));
      InputModalityScope.revealFocus(page);
      FocusEngine.of(page).focusStop(FocusMemory.routeKeyOf(page), _mine);
      await tester.pumpAndSettle();
      await _key(tester, LogicalKeyboardKey.arrowRight);
      expectFocus(_discover);
      // Off a TV a tab opens at a press alone.
      expect(stremioStateOf(tester).tab, StremioTab.addons);
      await _key(tester, LogicalKeyboardKey.enter);
      expect(stremioStateOf(tester).tab, StremioTab.discover);
      expectFocus(_discover);
      await _key(tester, LogicalKeyboardKey.arrowDown);
      expectFocus(_search);
    });
  });

  group('Discover', () {
    const cinemeta = StagedAddon.cinemeta();
    const subtitles = StagedAddon.openSubtitles();
    final listed = manyAddons(60);
    // As the directory gives them: Stremio's own two come first.
    final entries = [cinemeta, subtitles, ...listed];

    Rect card(WidgetTester tester, StagedAddon one) =>
        tester.getRect(find.byKey(ValueKey<String>('${one.entryStop}.fill')));

    for (final direction in TextDirection.values) {
      testWidgets(
        'is cards in two columns where there is room, as far from each '
        'other below as beside, ${direction.name}',
        (tester) async {
          await _open(tester, _many(), direction: direction);
          await _press(tester, _discover);
          for (final size in _windows) {
            await _draw(tester, size);
            _scroll(tester).jumpTo(0);
            await tester.pumpAndSettle();
            final isLtr = direction == TextDirection.ltr;
            double start(Rect box) => isLtr ? box.left : size.width - box.right;
            final [one, two, three] = [
              for (final it in entries.take(3)) card(tester, it),
            ];
            final why = '$size: $one, $two, $three';
            if (size.width < 1200) {
              expect(start(two), start(one), reason: why);
              expect(two.top, one.bottom, reason: why);
            } else {
              expect(two.top, one.top, reason: why);
              expect(start(two) - start(one), one.width + 16, reason: why);
              expect(two.width, one.width, reason: why);
              expect(start(three), start(one), reason: why);
              expect(three.top - one.bottom, 16, reason: why);
              expect(
                isLtr ? two.right : size.width - two.left,
                lessThanOrEqualTo(size.width - 48),
                reason: why,
              );
            }
            expect(tester.takeException(), isNull, reason: why);
          }
        },
      );
    }

    testWidgets(
      'the arrows go along a card into the one beside it, and down in '
      'their column',
      (tester) async {
        await _open(tester, _many(), size: const Size(1920, 1080));
        await _press(tester, _discover);
        final page = tester.element(find.byType(StremioPage));
        InputModalityScope.revealFocus(page);
        FocusEngine.of(page)
            .focusStop(FocusMemory.routeKeyOf(page), entries[2].entryStop);
        await tester.pumpAndSettle();
        for (final (key, to) in [
          (LogicalKeyboardKey.arrowRight, '${entries[2].entryStop}.control'),
          (LogicalKeyboardKey.arrowDown, '${entries[4].entryStop}.control'),
          (LogicalKeyboardKey.arrowRight, entries[5].entryStop),
          (LogicalKeyboardKey.arrowUp, entries[3].entryStop),
          (LogicalKeyboardKey.arrowLeft, entries[2].entryStop),
        ]) {
          await _key(tester, key);
          expect(focusedStopId(), to, reason: key.keyLabel);
        }
      },
    );

    /// The number of the first one that shows under the search, which has its gap
    /// to the rows with it.
    int top(WidgetTester tester) {
      final under = tester.getRect(hubStop(_search)).bottom + 17;
      return entries.indexWhere((one) {
        final fill = find.byKey(ValueKey<String>('${one.entryStop}.fill'));
        return fill.evaluate().isNotEmpty &&
            tester.getRect(fill).bottom > under;
      });
    }

    for (final (what, preset, sizes) in const [
      (
        'as a window is drawn from one column to two and back',
        FormFactorPreset.desktop,
        [Size(1100, 900), Size(1920, 900)],
      ),
      (
        'as a narrow window fills a screen, and back',
        FormFactorPreset.desktop,
        [Size(800, 700), Size(1920, 1080)],
      ),
      (
        'as a tablet turns',
        FormFactorPreset.tabletPortrait,
        [Size(834, 1194), Size(1194, 834)],
      ),
      (
        'as a smaller tablet turns',
        FormFactorPreset.tabletPortrait,
        [Size(800, 1280), Size(1280, 800)],
      ),
    ]) {
      testWidgets('keeps what is on top $what', (tester) async {
        await _open(tester, _many(), size: sizes.first, preset: preset);
        await _draw(tester, sizes.first);
        await _press(tester, _discover);
        _scroll(tester).jumpTo(2000);
        await tester.pumpAndSettle();
        final before = top(tester);
        expect(before, greaterThan(10));
        for (final size in [sizes.last, sizes.first, sizes.last]) {
          await _draw(tester, size);
          // Of two beside each other the first is on top.
          expect(top(tester), before - before % 2, reason: '$size');
          final (one, beside) = (
            card(tester, entries[before - before % 2]),
            card(tester, entries[before - before % 2 + 1]),
          );
          expect(beside.top == one.top, size == sizes.last, reason: '$size');
        }
        expect(tester.takeException(), isNull);
      });
    }

    for (final (from, to) in const [
      (Size(1100, 900), Size(1920, 900)),
      (Size(1920, 1080), Size(1100, 900)),
    ]) {
      testWidgets('who goes by keys stays on the card with the focus as the '
          'window goes from ${from.width.round()} dp to ${to.width.round()}, '
          'and back', (tester) async {
        await _open(tester, _many(), size: from);
        await _press(tester, _discover);
        final page = tester.element(find.byType(StremioPage));
        InputModalityScope.revealFocus(page);
        FocusEngine.of(page)
            .focusStop(FocusMemory.routeKeyOf(page), entries[2].entryStop);
        await tester.pumpAndSettle();
        final stop = entries[24].entryStop;
        for (var i = 0; i < 40 && !focusedStopId()!.startsWith(stop); i++) {
          await _key(tester, LogicalKeyboardKey.arrowDown);
        }
        final focus = focusedStopId();
        expect(focus, startsWith(stop));
        for (final size in [to, from, to]) {
          await _draw(tester, size);
          expect(focusedStopId(), focus, reason: '$size');
          final at = card(tester, entries[24]);
          expect(
            at.top,
            greaterThanOrEqualTo(tester.getRect(hubStop(_search)).bottom),
            reason: '$size',
          );
          expect(at.bottom, lessThanOrEqualTo(size.height), reason: '$size');
        }
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('keeps what is on top as a tablet turns while the list still '
        'glides', (tester) async {
      const upright = Size(834, 1194), turned = Size(1194, 834);
      await _open(tester, _many(), preset: FormFactorPreset.tabletPortrait);
      await _draw(tester, upright);
      await _press(tester, _discover);
      await tester.fling(find.byType(StremioPage), const Offset(0, -500), 3000);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 100));
      expect(_scroll(tester).isScrollingNotifier.value, isTrue);
      final before = top(tester);
      expect(before, greaterThan(5));
      await _draw(tester, turned);
      expect(top(tester), inInclusiveRange(before - 1, before + 3));
    });

    testWidgets('larger text has wider cards, and why the list isn\'t there '
        'stands right over "Retry"', (tester) async {
      final stage = StremioStage(
        directory: StremioDirectoryFailed(
          faultOf(CatalogFaultCode.timeout, host: 'directory.test'),
        ),
      );
      await _open(tester, stage, size: const Size(1280, 720), textScale: 2);
      await _press(tester, _discover);
      expect(card(tester, subtitles).left, card(tester, cinemeta).left);
      await _draw(tester, const Size(1760, 1400));
      final one = card(tester, cinemeta);
      expect(card(tester, subtitles).top, one.top);
      // So long and so large that it has more lines in a card's width.
      final note = tester.renderObject<RenderBox>(find.byType(NfInfoNote).last);
      expect(
        note.getDryLayout(BoxConstraints.tightFor(width: one.width)).height,
        greaterThan(note.size.height),
      );
      final retry = tester.getRect(
        hubStop('$stremioGroup.${StremioLine.retry}'),
      );
      expect(
        retry.top - tester.getRect(find.byType(NfInfoNote).last).bottom,
        inInclusiveRange(0, 16),
      );
    });

    testWidgets(
      'while it loads, what stands still are cards as well; why it isn\'t '
      'there has the whole width, and the cards over it stay where they are',
      (tester) async {
        final stage = StremioStage(addons: manyAddons(3, prefix: 'Mine'));
        await _open(tester, stage, size: const Size(1920, 1080));
        await tester.tap(hubStop(_discover));
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pump(const Duration(milliseconds: 400));
        final still = find.byKey(const ValueKey<String>('still-1'));
        expect(still, findsOneWidget);
        final first = tester.getRect(
          find.byKey(const ValueKey<String>('still-0')),
        );
        expect(tester.getRect(still).top, first.top);
        expect(tester.getRect(still).left, first.right + 16);
        final (one, two) = (card(tester, cinemeta), card(tester, subtitles));
        expect((two.top, two.left), (one.top, one.right + 16));
        stage.asks.last.answer(const StremioDirectoryOffline());
        await tester.pumpAndSettle();
        expect(card(tester, cinemeta), one);
        expect(card(tester, subtitles), two);
        const again = '$stremioGroup.${StremioLine.retry}';
        final retry = tester.getRect(hubStop(again));
        expect(retry.width, greaterThan(2 * first.width));
        final page = tester.element(find.byType(StremioPage));
        InputModalityScope.revealFocus(page);
        for (final over in [cinemeta, subtitles]) {
          FocusEngine.of(page)
              .focusStop(FocusMemory.routeKeyOf(page), over.entryStop);
          await tester.pumpAndSettle();
          await _key(tester, LogicalKeyboardKey.arrowDown);
          expect(focusedStopId(), again, reason: over.name);
          await _key(tester, LogicalKeyboardKey.arrowUp);
          expect(
            focusedStopId(),
            anyOf(cinemeta.entryStop, subtitles.entryStop),
            reason: over.name,
          );
        }
      },
    );

    testWidgets('one that is added there keeps its card and its place', (
      tester,
    ) async {
      await _open(tester, _many(), size: const Size(1920, 1080));
      await _press(tester, _discover);
      final before = [for (final one in entries.take(6)) card(tester, one)];
      await tester.tap(hubStop('${entries[3].entryStop}.control'));
      await tester.pumpAndSettle();
      expect(hubStop('${entries[3].entryStop}.control'), findsNothing);
      expect([for (final one in entries.take(6)) card(tester, one)], before);
    });
  });

  group('the kinds of titles', () {
    /// Enough of them that Discover has chips.
    StremioStage stage() => _many()
      ..lists([
        for (var i = 0; i < 12; i++)
          StagedAddon('Film $i', types: const ['movie']),
        for (var i = 0; i < 3; i++)
          StagedAddon('Station $i', types: const ['tv']),
      ]);
    const all = 'settings-stremio-kinds.all';
    const live = 'settings-stremio-kinds.kind-live';
    final film = const StagedAddon('Film 0').entryStop;
    final station = const StagedAddon('Station 0').entryStop;

    testWidgets(
      'narrow a long Discover, one at a time, and stand over it alone',
      (tester) async {
        await _open(tester, stage());
        expect(hubStop(all), findsNothing);
        await _press(tester, _discover);
        expect(
          [
            for (final chip in tester.widgetList<NfChip>(find.byType(NfChip)))
              (chip.label, chip.selected),
          ],
          [
            ('All', true),
            ('Movies', false),
            ('Live TV', false),
            ('Series', false),
          ],
        );
        await _press(tester, live);
        expect(hubStop(station), findsOneWidget);
        expect(hubStop(film), findsNothing);
        expect(_scroll(tester).pixels, 0);
        // The same press again takes it away, as "All" does.
        await _press(tester, live);
        expect(hubStop(film), findsOneWidget);
        await _press(tester, live);
        await _press(tester, all);
        expect(hubStop(film), findsOneWidget);
      },
    );

    testWidgets('stand beside the search where there is room, and else under '
        'it', (tester) async {
      await _open(tester, stage());
      await _press(tester, _discover);
      Rect box(String stop) => tester.getRect(hubStop(stop));
      expect(box(all).left, greaterThan(box(_search).right));
      expect(box(all).center.dy, closeTo(box(_search).center.dy, 1));
      await _draw(tester, const Size(1000, 800));
      expect(box(all).top, greaterThan(box(_search).bottom));
      expect(box(all).bottom, lessThan(box(film).top));
    });

    testWidgets('on a TV they are between the tabs and the rows', (
      tester,
    ) async {
      final list = stage();
      final remote = await HubRemote.open(
        tester,
        list.hub,
        location: '/settings/stremio',
        more: list.more,
      );
      await remote.place(_mine);
      for (final (key, to) in [
        ('R', _discover),
        ('D', all),
        ('D', const StagedAddon.cinemeta().entryStop),
        ('U', all),
        ('R', 'settings-stremio-kinds.kind-movie'),
        ('R', live),
        ('O', live),
        ('D', station),
        ('U', live),
        ('U', _discover),
        ('D', live),
      ]) {
        expect(await remote.to(key), to, reason: '$key to $to');
      }
    });
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets('both tabs stand whole in a window of any shape, at '
        '${(scale * 100).round()} % text', (tester) async {
      await _open(tester, _many(addons: 12), textScale: scale);
      for (final tab in [_discover, _mine]) {
        await tester.ensureVisible(hubStop(tab));
        await tester.pumpAndSettle();
        await _press(tester, tab);
        for (final size in _windows) {
          await _draw(tester, size);
          expect(tester.takeException(), isNull, reason: '$tab at $size');
          for (final stop in [_check, _add]) {
            final box = tester.getRect(hubStop(stop));
            expect(
              box.left >= 0 && box.right <= size.width,
              isTrue,
              reason: '$stop is at $box in $size',
            );
          }
        }
        await _draw(tester, _windows.first);
        _scroll(tester).jumpTo(0);
        await tester.pumpAndSettle();
      }
    });
  }
}
