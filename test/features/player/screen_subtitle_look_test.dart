/// The viewer's subtitle settings on a running player, changed on the player's
/// own page and seen through the real screen. What the engine is told as it is
/// made: neutral_open_test.dart.
///
/// Harness rules apply - `settle`, never `pumpAndSettle`, and every test
/// unmounts in-body so no watchdog timer outlives it.
library;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/features/player/presentation/screen/player_toasts.dart';
import 'package:skystream/features/player/presentation/view_models/player_stops.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../support/memory_preferences.dart';
import 'support/engine_driver.dart';
import 'support/panel_finders.dart';
import 'support/player_finders.dart';
import 'vlc_screen_harness.dart';

void main() => onEveryEngine(_cases);

void _cases() {
  setUp(installEngineMocks);
  tearDown(removeEngineMocks);

  testWidgets('a step on the Subtitle style page is saved, shown on the page '
      'and handed to the engine', (tester) async {
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    final store = MemoryPreferences();
    await pumpPlayer(
      tester,
      overrides: [preferencesProvider.overrideWithValue(store)],
    );
    await sendFirstFrame(tester);
    await revealPlayerControls(tester);
    await tester.tap(playerButton(PlayerStop.options));
    await settle(tester);
    await tester.tap(find.text(l10n.subtitles));
    await settle(tester);
    // A television's way there: down the tab to the row, and Select.
    for (var i = 0; i < 12 && focusedPanelRow() != l10n.subtitleStyle; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await settle(tester);
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.select, platform: 'android');
    await settle(tester);
    expect(focusedPanelRow(), l10n.textSize);

    final before = subtitleScaleAsked;
    // The page opens on Size, and a remote's Right is one step.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await settle(tester);

    expect(store.peekRaw('player_sub_size'), 23.0, reason: 'saved');
    expect(
      find.descendant(
        of: panelRow(l10n.textSize),
        matching: find.text('23', skipOffstage: false),
      ),
      findsOneWidget,
      reason: 'the screen hands the page the settings it changed',
    );
    expect(subtitleScaleAsked / before, closeTo(23 / 22, 0.001));

    await tester.pumpWidget(const SizedBox());
  }, variant: texturePlatform);

  testWidgets('a step that cannot be saved is said over the film', (
    tester,
  ) async {
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    await pumpPlayer(
      tester,
      overrides: [preferencesProvider.overrideWithValue(FullPreferences())],
    );
    await sendFirstFrame(tester);
    await revealPlayerControls(tester);
    await tester.tap(playerButton(PlayerStop.options));
    await settle(tester);
    await tester.tap(find.text(l10n.subtitles));
    await settle(tester);
    for (var i = 0; i < 12 && focusedPanelRow() != l10n.subtitleStyle; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await settle(tester);
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.select, platform: 'android');
    await settle(tester);
    expect(focusedPanelRow(), l10n.textSize);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await settle(tester);

    // The app's own toasts are held back while the player is on top.
    expect(
      find.descendant(
        of: find.byType(PlayerToasts),
        matching: find.textContaining("Couldn't save this."),
      ),
      findsOneWidget,
    );

    await tester.pumpWidget(const SizedBox());
  }, variant: texturePlatform);
}
