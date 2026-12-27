// The first focus of the app's pages when a key opened them, off a TV (28 December
// 2026: with the phone as a computer's remote, or with a keyboard, a page had none, and
// the first arrow seemed to do nothing).
//
// What the rule is, KeyEntryFocus's own tests say; that each page has something in sight
// to start at, every_screen_test, every_state_test and every_setting_test.
import 'dart:async' show unawaited;

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show AppDestination, ProviderSectionGrid;
import 'package:sky_test/sky_test.dart'
    show
        FormFactorPreset,
        expectFocus,
        findStop,
        focusedStopId,
        press,
        stopNode;
import 'package:skystream/common/navigation/app_navigator_provider.dart'
    show appNavigatorProvider;

import '../../support/grid_fakes.dart';
import '../../support/pump_router_app.dart';

const _grid = ProviderSectionGrid('alpha', 'trending', name: 'Trending Now');

void main() {
  for (final preset in [
    FormFactorPreset.desktop,
    FormFactorPreset.phonePortrait,
  ]) {
    testWidgets(
      '${preset.name}: a page opened by a key starts at its first card, '
      'and Back goes to the stop that was left',
      (tester) async {
        final source = FakeGridSource();
        final app = await pumpGridRouterApp(tester, source, preset: preset);
        await press(tester, 'D');
        stopNode('home-add-repository')!.requestFocus();
        await tester.pump();
        expectFocus('home-add-repository');

        unawaited(app.container.read(appNavigatorProvider).openGrid(_grid));
        await tester.pumpAndSettle();
        source.fetches.single.answer(gridItems(40), more: false);
        await settleGridPage(tester);
        expectFocus('grid.0');

        await press(tester, 'B');
        await tester.pumpAndSettle();
        expectFocus('home-add-repository');
      },
    );

    testWidgets('${preset.name}: one opened by a finger has none', (
      tester,
    ) async {
      final source = FakeGridSource();
      final app = await pumpGridRouterApp(tester, source, preset: preset);
      await press(tester, 'D');
      await tester.tapAt(const Offset(4, 300));
      unawaited(app.container.read(appNavigatorProvider).openGrid(_grid));
      await tester.pumpAndSettle();
      source.fetches.single.answer(gridItems(40), more: false);
      await settleGridPage(tester);
      expect(focusedStopId(), isNull);
    });

    testWidgets(
      '${preset.name}: a tab chosen on the pill leaves the focus there',
      (tester) async {
        final app = await pumpRouterApp(tester, preset: preset);
        stopNode('nav.library')!.requestFocus();
        await tester.pump();
        await press(tester, 'O');
        await tester.pumpAndSettle();
        expect(app.location, '/library');
        expectFocus('nav.library');
      },
    );

    testWidgets(
      '${preset.name}: a tab that a shortcut opens starts on its page',
      (tester) async {
        final app = await pumpRouterApp(tester, preset: preset);
        await press(tester, 'D');
        app.container.read(appNavigatorProvider).goTab(AppDestination.library);
        await tester.pumpAndSettle();
        expect(app.location, '/library');
        final stop = focusedStopId();
        expect(stop, startsWith('library-'));
        expect(findStop(stop!), findsOneWidget);
      },
    );
  }
}
