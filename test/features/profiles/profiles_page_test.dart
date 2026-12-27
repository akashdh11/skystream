import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_test/sky_test.dart';
import 'package:skystream/features/profiles/profiles.dart';

import '../../support/app_golden.dart';
import 'support.dart';

Future<void> _pump(
  WidgetTester tester,
  Device device, {
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  Locale? locale,
}) async {
  await pumpAppScreen(
    tester,
    const ProfilesPage(group: 'settings-profiles'),
    preset: preset,
    locale: locale,
    container: device.container,
  );
  await tester.pumpAndSettle();
}

void main() {
  useDeviceSettings();
  testWidgets('who is alone finds themselves and the way to a second one', (
    tester,
  ) async {
    final device = Device(
      profiles: const [Profile(id: Profile.firstId, position: 0)],
      pins: const {},
    );
    await _pump(tester, device);
    expect(find.text('Profile 1'), findsOneWidget);
    expect(find.text('Add profile'), findsOneWidget);
    // There is no picture on Home for one alone.
    expect(find.textContaining('picture at the top of Home'), findsNothing);
  });

  testWidgets('a press changes a profile, and opens none', (tester) async {
    final device = Device();
    await _pump(tester, device);
    expect(find.textContaining('picture at the top of Home'), findsOneWidget);
    await tester.tap(find.text('Ravi'));
    await tester.pumpAndSettle();
    expect(find.text('Edit profile'), findsOneWidget);
    expect(device.open, Profile.firstId);
  });

  testWidgets('one with a PIN asks for it here too', (tester) async {
    await _pump(tester, Device());
    await tester.tap(find.text('Maya'));
    await tester.pumpAndSettle();
    expect(find.text('PIN for Maya'), findsOneWidget);
    expect(find.text('Edit profile'), findsNothing);
  });

  for (final preset in FormFactorPreset.values) {
    testWidgets('the page fits, in large text and from right to left too: '
        '${preset.name}', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      for (final locale in const [Locale('en'), Locale('ar')]) {
        await _pump(tester, Device(), preset: preset, locale: locale);
        expect(find.text('Maya'), findsOneWidget);
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });
  }
}
