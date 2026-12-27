/// Auto's cap from the quality preference, on the real screen over a mocked
/// engine. The Quality tab and a pick in it: "the quality" in
/// neutral_abilities_test.dart.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:skystream/features/settings/presentation/player_settings_provider.dart';

import 'support/engine_driver.dart';
import 'vlc_screen_harness.dart';

void main() => onEveryEngine(_cases);

void _cases() {
  setUp(installEngineMocks);
  tearDown(removeEngineMocks);

  /// A 1080p television: its size asks for nothing, only the preference does.
  Future<void> playOnFullHd(
    WidgetTester tester, {
    PlayerSettings settings = const PlayerSettings(),
  }) => pumpPlayer(
    tester,
    settings: settings,
    panelPhysicalSize: const Size(1920, 1080),
    panelDevicePixelRatio: 2,
  );

  group('Auto follows the quality preference', () {
    testWidgets(
      'a 720p preference caps it at 720 on Wi-Fi',
      variant: texturePlatform,
      (tester) async {
        await playOnFullHd(
          tester,
          settings: const PlayerSettings(wifiQuality: QualityPreference.q720),
        );

        expect(heightCapAsked(), 720);

        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      "on mobile data it is mobile data's preference",
      variant: texturePlatform,
      (tester) async {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
              connectivityChannel,
              (call) async => <String>['mobile'],
            );
        await playOnFullHd(
          tester,
          settings: const PlayerSettings(
            wifiQuality: QualityPreference.q1080,
            mobileQuality: QualityPreference.q480,
          ),
        );

        expect(heightCapAsked(), 480);

        await tester.pumpWidget(const SizedBox());
      },
    );

    for (final (preference, most) in const [
      (QualityPreference.automatic, null),
      (QualityPreference.any, null),
      (QualityPreference.q1080, 1080),
      (QualityPreference.q4k, 2160),
    ]) {
      testWidgets(
        '${preference.name} asks for ${most ?? 'no limit'}, whatever the screen',
        variant: texturePlatform,
        (tester) async {
          await playOnFullHd(
            tester,
            settings: PlayerSettings(wifiQuality: preference),
          );

          expect(heightCapAsked(), most);

          await tester.pumpWidget(const SizedBox());
        },
      );
    }
  });
}
