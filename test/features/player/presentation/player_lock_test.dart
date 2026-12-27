// The lock over the player: any touch shows the way out, only the way out takes
// it, and nothing below gets a touch.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sky_test/sky_test.dart' show skipGoldens;
import 'package:skystream/features/player/application/chrome_visibility_controller.dart';
import 'package:skystream/features/player/presentation/input/player_focus.dart';
import 'package:skystream/features/player/presentation/player_keys.dart';
import 'package:skystream/features/player/presentation/screen/player_lock.dart';
import 'package:skystream/features/player/presentation/view_models/player_metrics.dart';
import 'package:skystream/features/player/presentation/view_models/player_stops.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../../support/app_golden.dart' show loadAppTestFonts;
import '../support/effect_layers.dart';

class _Locked {
  _Locked([this.device = DeviceClass.phone]);

  final DeviceClass device;
  final chrome = ChromeVisibilityController(isPlaying: () => true);
  final focus = PlayerFocus();
  int touched = 0;
  int unlocked = 0;

  Future<void> show(
    WidgetTester tester, {
    Size window = const Size(844, 390),
    Locale locale = const Locale('en'),
    double textScale = 1,
  }) async {
    tester.view
      ..physicalSize = window
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: MediaQuery.withClampedTextScaling(
          minScaleFactor: textScale,
          maxScaleFactor: textScale,
          child: ColoredBox(
            color: const Color(0xFF808080),
            child: Focus(
              focusNode: focus.film,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  GestureDetector(onTap: () => touched++),
                  PlayerLock(
                    device: device,
                    chrome: chrome,
                    focus: focus,
                    onUnlock: () => unlocked++,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await settle(tester);
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  /// The chip goes as its time runs out.
  Future<void> hide(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 3));
    await settle(tester);
    expect(_chip, findsNothing);
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    focus.dispose();
    chrome.dispose();
  }
}

final _chip = find.byKey(PlayerKeys.unlockChip);

void main() {
  setUpAll(loadAppTestFonts);

  testWidgets('any touch shows the chip, and only a tap on it unlocks', (
    tester,
  ) async {
    final player = _Locked();
    await player.show(tester);
    final chip = tester.getCenter(_chip);
    await player.hide(tester);

    // Where the chip will be, too: that touch was for no chip.
    for (final at in [const Offset(100, 60), chip]) {
      await tester.tapAt(at);
      await player.settle(tester);
      expect(_chip, findsOneWidget);
      expect(player.unlocked, 0);
      await player.hide(tester);
    }

    await tester.tapAt(chip);
    await player.settle(tester);
    await tester.tap(_chip);
    expect(player.unlocked, 1);
    expect(player.touched, 0, reason: 'nothing gets through');
    await player.close(tester);
  });

  testWidgets('a chip that fades out takes no tap any more', (tester) async {
    final player = _Locked();
    await player.show(tester);
    final chip = tester.getCenter(_chip);
    await tester.pump(const Duration(milliseconds: 2750));
    await tester.pump(const Duration(milliseconds: 50));
    expect(_chip, findsOneWidget, reason: 'half gone');
    expect(effectLayers(tester, find.byType(PlayerLock)), [
      tester.getRect(_chip),
    ], reason: 'what fades is no larger than the chip');
    await tester.tapAt(chip);
    await tester.pump();
    expect(player.unlocked, 0);
    await player.settle(tester);
    await tester.tap(_chip);
    expect(player.unlocked, 1, reason: 'that tap has brought it back');
    await player.close(tester);
  });

  testWidgets('a finger that stays down keeps it up no longer', (tester) async {
    final player = _Locked();
    await player.show(tester);
    await player.hide(tester);
    final finger = await tester.startGesture(const Offset(100, 60));
    await player.settle(tester);
    expect(_chip, findsOneWidget);
    await player.hide(tester);
    await finger.up();
    await player.close(tester);
  });

  testWidgets('keys get to the chip, and OK of a controller presses it', (
    tester,
  ) async {
    FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.alwaysTraditional;
    addTearDown(
      () => FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.automatic,
    );
    final player = _Locked(DeviceClass.tablet);
    await player.show(tester);
    player.focus.enter(WayIn.tab);
    await player.settle(tester);
    expect(player.focus.at, PlayerStop.unlock);
    await tester.sendKeyEvent(LogicalKeyboardKey.gameButtonA);
    expect(player.unlocked, 1);

    await player.hide(tester);
    expect(player.focus.at, isNull, reason: 'the keys are the player\'s');
    await player.close(tester);
  });

  testWidgets('a screen reader always has something to press', (tester) async {
    final semantics = tester.ensureSemantics();
    final player = _Locked();
    await player.show(tester);
    expect(find.bySemanticsLabel('Unlock'), findsOneWidget);
    await player.hide(tester);
    expect(find.bySemanticsLabel('Unlock'), findsNothing);
    tester.semantics.tap(find.semantics.byLabel('Show controls'));
    await player.settle(tester);
    expect(_chip, findsOneWidget);
    await player.close(tester);
    semantics.dispose();
  });

  testWidgets('it fits, in every language and with the largest type', (
    tester,
  ) async {
    for (final locale in const ['en', 'hi', 'kn', 'de', 'ar']) {
      final player = _Locked();
      await player.show(
        tester,
        window: const Size(320, 568),
        locale: Locale(locale),
        textScale: 2,
      );
      expect(tester.takeException(), isNull, reason: locale);
      expect(tester.getRect(_chip).height, greaterThanOrEqualTo(48));
      await player.close(tester);
    }
  });

  testWidgets('golden: it looks like this', skip: skipGoldens, (tester) async {
    final player = _Locked();
    await player.show(tester);
    await expectLater(
      find.byType(PlayerLock),
      matchesGoldenFile('goldens/player_lock_phone.png'),
    );
    await player.close(tester);
  });
}
