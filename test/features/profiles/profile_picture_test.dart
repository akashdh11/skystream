import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfFace, NfFaceLook, NfIcons;
import 'package:sky_core/sky_core.dart' show SettingsPage;
import 'package:sky_data/sky_data.dart';
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/profiles/profiles.dart';
import 'package:skystream/features/profiles/profiles.dart';

import '../../support/app_golden.dart';
import '../developer/support/fakes.dart' show FakeNavigator;
import 'support.dart';

/// A line with the picture at its end, as Home's header is.
class _Line extends ConsumerWidget {
  const _Line();

  @override
  Widget build(BuildContext context, WidgetRef ref) => Align(
    alignment: AlignmentDirectional.topEnd,
    child: showsProfilePicture(ref)
        ? const ProfilePicture()
        : const Text('nobody else'),
  );
}

void main() {
  useDeviceSettings();
  late FakeNavigator navigator;
  setUp(() => navigator = FakeNavigator());

  Future<Device> pump(
    WidgetTester tester, {
    FormFactorPreset preset = FormFactorPreset.desktop,
    List<Profile> profiles = three,
  }) async {
    final device = Device(profiles: profiles, navigator: navigator);
    await pumpAppScreen(
      tester,
      const _Line(),
      preset: preset,
      container: device.container,
    );
    await tester.pumpAndSettle();
    return device;
  }

  testWidgets('who is alone has none', (tester) async {
    await pump(tester, profiles: [three.first]);
    expect(find.text('nobody else'), findsOneWidget);
    expect(find.byType(NfFace), findsNothing);
  });

  for (final preset in [
    FormFactorPreset.phonePortrait,
    FormFactorPreset.desktop,
    FormFactorPreset.tv,
  ]) {
    testWidgets('its menu opens another profile, one with a PIN after that: '
        '${preset.name}', (tester) async {
      final handle = tester.ensureSemantics();
      final device = await pump(tester, preset: preset);
      expect(tester.widget<NfFace>(find.byType(NfFace)).look, NfFaceLook.smile);
      expect(find.bySemanticsLabel('Akira, Switch profile'), findsOneWidget);

      await tester.tap(find.byType(ProfilePicture));
      await tester.pumpAndSettle();
      expect(find.byIcon(NfIcons.lock), findsOneWidget);
      expect(find.bySemanticsLabel('Maya, asks for a PIN'), findsOneWidget);
      await tester.tap(find.text('Ravi'));
      await tester.pumpAndSettle();
      expect(device.open, raviId);
      expect(
        tester.widget<NfFace>(find.byType(NfFace)).look,
        NfFaceLook.shades,
      );

      await tester.tap(find.byType(ProfilePicture));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Maya'));
      await tester.pumpAndSettle();
      expect(find.text('PIN for Maya'), findsOneWidget);
      expect(device.open, raviId);
      await typePin(tester, '4711');
      expect(device.open, mayaId);
      handle.dispose();
    });
  }

  testWidgets('the one that is open is not opened again, and "Edit profiles" '
      'leads to Settings', (tester) async {
    final device = await pump(tester);
    final open = device.container.read(profilesProvider).value;
    await tester.tap(find.byType(ProfilePicture));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Akira'));
    await tester.pumpAndSettle();
    expect(device.container.read(profilesProvider).value, same(open));

    await tester.tap(find.byType(ProfilePicture));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit profiles'));
    await tester.pumpAndSettle();
    expect(navigator.pages, [SettingsPage.profiles]);
  });
}
