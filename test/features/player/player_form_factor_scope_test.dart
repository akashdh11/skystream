import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show FormFactor;
import 'package:skystream/core/providers/device_info_provider.dart';
import 'package:skystream/features/player/data/player_platform_service.dart'
    show PlayerFormFactor, fullScreenModeActive;
import 'package:skystream/features/player/presentation/player_form_factor_scope.dart';
import 'package:skystream/features/player/presentation/player_keys.dart';

import 'support/engine_driver.dart';
import 'vlc_screen_harness.dart';

/// The player's form factor: the kit's, with the two things only the player
/// adds to it - "not known yet", and a desktop in Full screen mode as a
/// television - and the scope that hands the screen's one answer down.
void main() {
  group('playerFormFactorFrom', () {
    FormFactor kit({
      bool tv = false,
      bool desktop = false,
      Size window = const Size(390, 844),
    }) => FormFactor.resolve(
      isTv: tv,
      isDesktopOs: desktop,
      windowSize: window,
      hasPointer: desktop,
    );

    test('television hardware is a television', () {
      expect(
        playerFormFactorFrom(
          kit(tv: true, window: const Size(960, 540)),
          profileKnown: true,
          fullScreenMode: false,
        ),
        PlayerFormFactor.tv,
      );
    });

    test('desktop Full screen mode makes only the player a television', () {
      final desktop = kit(desktop: true, window: const Size(1440, 900));

      expect(
        playerFormFactorFrom(desktop, profileKnown: true, fullScreenMode: true),
        PlayerFormFactor.tv,
      );
      expect(desktop.isTv, isFalse, reason: "the kit's own answer stands");
    });

    test('desktop, tablet and phone map one to one', () {
      PlayerFormFactor of(FormFactor kit) =>
          playerFormFactorFrom(kit, profileKnown: true, fullScreenMode: false);

      expect(
        of(kit(desktop: true, window: const Size(1440, 900))),
        PlayerFormFactor.desktop,
      );
      expect(
        of(kit(desktop: true)),
        PlayerFormFactor.desktop,
        reason: 'a desktop window as small as a phone is still a desktop',
      );
      expect(of(kit(window: const Size(834, 1194))), PlayerFormFactor.tablet);
      expect(of(kit()), PlayerFormFactor.phone);
    });

    test('an unresolved profile is unknown, never a guess', () {
      for (final fullScreenMode in [false, true]) {
        expect(
          playerFormFactorFrom(
            kit(),
            profileKnown: false,
            fullScreenMode: fullScreenMode,
          ),
          PlayerFormFactor.unknown,
        );
      }
    });
  });

  testWidgets('a new form reaches whoever read it, the same one does not', (
    tester,
  ) async {
    final read = <PlayerFormFactor?>[];
    // One widget throughout, so only the scope can make it build again.
    final reader = Builder(
      builder: (context) {
        read.add(PlayerFormFactorScope.maybeOf(context));
        return const SizedBox();
      },
    );

    await tester.pumpWidget(reader);
    expect(read, [null], reason: 'no scope is no answer, not a guess');

    read.clear();
    for (final form in [
      PlayerFormFactor.unknown,
      PlayerFormFactor.phone,
      PlayerFormFactor.phone,
    ]) {
      await tester.pumpWidget(PlayerFormFactorScope(form: form, child: reader));
    }
    expect(read, [PlayerFormFactor.unknown, PlayerFormFactor.phone]);
  });

  group(
    'the screen installs one scope',
    () => onEveryEngine(() {
      setUp(installEngineMocks);
      tearDown(removeEngineMocks);

      PlayerFormFactor overControls(WidgetTester tester) =>
          PlayerFormFactorScope.of(
            tester.element(find.byKey(PlayerKeys.controls)),
          );

      testWidgets('with the shim answer', variant: texturePlatform, (
        tester,
      ) async {
        await pumpPlayer(tester);
        await sendFirstFrame(tester);

        expect(find.byType(PlayerFormFactorScope), findsOneWidget);
        expect(overControls(tester), PlayerFormFactor.tv);

        await sendEvent(tester, snapshot(state: 'paused'));
      });

      testWidgets(
        'that calls a desktop in Full screen mode a television',
        variant: texturePlatform,
        (tester) async {
          fullScreenModeActive.value = true;
          addTearDown(() => fullScreenModeActive.value = false);
          await pumpPlayer(
            tester,
            profile: const DeviceProfile(isTv: false, isDesktopOS: true),
          );
          await sendFirstFrame(tester);

          expect(overControls(tester), PlayerFormFactor.tv);

          await sendEvent(tester, snapshot(state: 'paused'));
        },
      );
    }),
  );
}
