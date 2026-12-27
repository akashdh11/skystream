// The arrows between a tab's page and the navigation's pill, over the real router
// (the owner's word of 28 December 2026): who steers a computer with a phone has
// arrows, OK and Back alone, and no Tab. The TV's rail is tv_shell_focus_test.dart's.
import 'dart:async' show unawaited;

import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show AppDestination, ProviderSectionGrid;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, findStop, focusedStopId, press;
import 'package:skystream/common/navigation/app_navigator_provider.dart';

import '../../support/grid_fakes.dart';
import '../../support/pump_router_app.dart';
import '../../support/settings_stops.dart';

/// Every window with a pill, and the press that goes to it.
const _pills = {
  FormFactorPreset.phonePortrait: 'D',
  FormFactorPreset.phoneLandscape: 'U',
  FormFactorPreset.tabletPortrait: 'U',
  FormFactorPreset.tabletLandscape: 'U',
  FormFactorPreset.desktop: 'U',
  FormFactorPreset.desktopNarrow: 'D',
};

String _back(String to) => to == 'U' ? 'D' : 'U';

/// Presses [arrow] until the pill has the focus, and says from which stop it went
/// there.
Future<String?> _toPill(WidgetTester tester, String arrow) async {
  if (focusedStopId() == null) await press(tester, arrow);
  for (var i = 0; i < 60; i++) {
    final from = focusedStopId();
    await press(tester, arrow, between: const Duration(milliseconds: 300));
    if (focusedStopId()?.startsWith('nav.') ?? false) return from;
  }
  fail('The pill is not reached; the focus is on ${focusedStopId()}');
}

void main() {
  for (final MapEntry(key: preset, value: to) in _pills.entries) {
    testWidgets(
      '${preset.name}: the arrows go to the pill from every tab, onto '
      'the tab on show, and back to where they were',
      (tester) async {
        for (final tab in AppDestination.values) {
          await tester.pumpWidget(const SizedBox());
          await pumpRouterApp(tester, preset: preset, location: '/${tab.name}');
          await tester.pump(const Duration(milliseconds: 600));
          final from = await _toPill(tester, to);
          expectFocus('nav.${tab.name}');
          expect(from, isNotNull, reason: '${tab.name}: it went from a stop');
          await press(tester, to);
          expectFocus('nav.${tab.name}');
          await press(tester, _back(to));
          expect(focusedStopId(), from, reason: tab.name);
        }
      },
    );
  }

  for (final preset in [
    FormFactorPreset.phonePortrait,
    FormFactorPreset.desktop,
  ]) {
    final to = _pills[preset]!;
    testWidgets('${preset.name}: Left and Right walk the pill and stay at its '
        'ends, and OK changes the tab and stays on it', (tester) async {
      final app = await pumpRouterApp(tester, preset: preset);
      await _toPill(tester, to);
      expectFocus('nav.home');
      await press(tester, 'L');
      expectFocus('nav.home');
      final walked = <String>[];
      while (walked.lastOrNull != focusedStopId()) {
        walked.add(focusedStopId()!);
        await press(tester, 'R');
      }
      expect(walked, hasLength(AppDestination.values.length));
      expect(app.location, '/home', reason: 'the arrows change no tab');
      while (focusedStopId() != 'nav.settings') {
        await press(tester, 'L');
      }
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect(app.location, startsWith('/settings'));
      expectFocus('nav.settings');
      // On, over the next tab, without the page between.
      await press(tester, 'L');
      final next = focusedStopId()!.substring('nav.'.length);
      expect(next, isNot('settings'));
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect(app.location, '/$next');
      expectFocus('nav.$next');
      await press(tester, _back(to));
      expect(focusedStopId(), isNot(startsWith('nav.')));
      expect(focusedStopId(), isNotNull);
    });
  }

  testWidgets('a tab comes back to the stop it was left at', (tester) async {
    await pumpRouterApp(
      tester,
      preset: FormFactorPreset.desktop,
      location: '/settings',
    );
    await press(tester, 'D');
    expectFocus(settingsFirstStop);
    final from = await _toPill(tester, 'U');
    expectFocus('nav.settings');
    await press(tester, 'L O');
    await tester.pumpAndSettle();
    expect(focusedStopId(), isNot('nav.settings'));
    await press(tester, 'R O');
    await tester.pumpAndSettle();
    expectFocus('nav.settings');
    await press(tester, 'D');
    expectFocus(from!);
  });

  testWidgets(
    'from right to left, the arrows walk it by the sides of the screen',
    (tester) async {
      await pumpRouterApp(
        tester,
        preset: FormFactorPreset.desktop,
        textDirection: TextDirection.rtl,
      );
      await _toPill(tester, 'U');
      expectFocus('nav.home');
      await press(tester, 'R');
      expectFocus('nav.home');
      await press(tester, 'L');
      expect(focusedStopId(), allOf(startsWith('nav.'), isNot('nav.home')));
    },
  );

  testWidgets('a page that was pushed has no pill: the press stays', (
    tester,
  ) async {
    final source = FakeGridSource();
    final app = await pumpGridRouterApp(
      tester,
      source,
      preset: FormFactorPreset.desktop,
    );
    unawaited(
      app.container
          .read(appNavigatorProvider)
          .openGrid(
            const ProviderSectionGrid('alpha', 'trending', name: 'Trending'),
          ),
    );
    await tester.pumpAndSettle();
    source.fetches.single.answer(gridItems(8), more: false);
    await settleGridPage(tester);
    await press(tester, 'D');
    for (var i = 0; i < 6; i++) {
      await press(tester, 'U');
      expect(focusedStopId(), isNot(startsWith('nav.')));
    }
    expect(focusedStopId(), isNotNull);
  });

  testWidgets('a sheet over the tab keeps the arrows', (tester) async {
    await pumpRouterApp(tester, preset: FormFactorPreset.desktop);
    await press(tester, 'D');
    while (focusedStopId() != 'home-add-repository') {
      await press(tester, 'D');
    }
    await press(tester, 'O');
    await tester.pumpAndSettle();
    expect(focusedStopId(), isNot('home-add-repository'));
    for (final key in ['U', 'U', 'U', 'U', 'D', 'D', 'D', 'D', 'D']) {
      await press(tester, key);
      expect(focusedStopId(), isNot(startsWith('nav.')), reason: key);
    }
  });

  testWidgets('a click on a tab leaves the focus out of the pill', (
    tester,
  ) async {
    await pumpRouterApp(tester, preset: FormFactorPreset.desktop);
    await press(tester, 'D');
    await tester.tap(findStop('nav.settings'));
    await tester.pumpAndSettle();
    expect(focusedStopId(), isNot(startsWith('nav.')));
    await press(tester, 'D');
    expectFocus(settingsFirstStop);
  });

  testWidgets('the focus stays on the pill as the window is dragged to '
      'another shape', (tester) async {
    await pumpRouterApp(tester, preset: FormFactorPreset.desktop);
    await _toPill(tester, 'U');
    expectFocus('nav.home');
    final back = tester.view.physicalSize;
    tester.view.physicalSize =
        const Size(400, 800) * tester.view.devicePixelRatio;
    await tester.pumpAndSettle();
    expectFocus('nav.home');
    // It is at the bottom now.
    await press(tester, 'D');
    expectFocus('nav.home');
    await press(tester, 'U');
    expect(focusedStopId(), isNot(startsWith('nav.')));
    tester.view.physicalSize = back;
    await tester.pumpAndSettle();
  });

  testWidgets('Tab goes past the pill in one step, as before', (tester) async {
    await pumpRouterApp(tester, preset: FormFactorPreset.desktop);
    await _toPill(tester, 'U');
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(focusedStopId(), isNot(startsWith('nav.')));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pump();
    expectFocus('nav.home');
  });
}
