import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show FocusEngine, FocusMemory, FormFactor;
import 'package:sky_test/sky_test.dart';
import 'package:skystream/app/settings/app_settings.dart' show appSettings;
import 'package:skystream/app/settings/settings_tree_provider.dart'
    show settingsTreeProvider;
import 'package:skystream/common/settings/settings.dart' show SettingsScope;
import 'package:skystream/features/settings/settings.dart'
    show SettingsPlacePage, SettingsScreen;

import '../../../integration_test/perf/support/settings_steps.dart';
import '../../support/pump_router_app.dart';

/// The way `integration_test/perf/settings_dpad_hold_test.dart` goes on a
/// device, whose hold fails when it ends elsewhere: here each end is pinned on
/// every run.
void main() {
  for (final (name, preset, twoPanes) in const [
    ('a TV', FormFactorPreset.tv, true),
    ('a tablet on its side', FormFactorPreset.tabletLandscape, true),
    ('a phone', FormFactorPreset.phonePortrait, false),
  ]) {
    testWidgets(
      'on $name Down held goes through the list to the long page, and '
      'down twenty of its stops',
      (tester) async {
        final app = await pumpRouterApp(
          tester,
          preset: preset,
          location: '/settings',
          overrides: [
            settingsTreeProvider.overrideWith((_) => withLongPage(appSettings)),
          ],
        );
        await tester.pumpAndSettle();
        final list = tester.element(find.byType(SettingsScreen));
        final sections = app.container
            .read(settingsTreeProvider)
            .shown(
              SettingsScope(
                device: FormFactor.peek(list).device,
                platform: defaultTargetPlatform,
                watch: app.container.read,
              ),
            );
        void focusOn(Finder screen, String stopId) {
          final context = tester.element(screen);
          expect(
            FocusEngine.of(context)
                .focusStop(FocusMemory.routeKeyOf(context), stopId),
            isTrue,
            reason: stopId,
          );
        }

        focusOn(
          find.byType(SettingsScreen),
          'settings-list.${sections.first.id}',
        );
        await tester.pump();
        await hold(
          tester,
          'D',
          repeats: sections.length - 2,
          initialDelay: const Duration(milliseconds: 400),
        );
        expectFocus('settings-list.$longSection');

        await press(tester, twoPanes ? 'R' : 'O');
        await tester.pumpAndSettle();
        if (!twoPanes) focusOn(find.byType(SettingsPlacePage), longPageStart);
        await tester.pump();
        expectFocus(longPageStart);
        await hold(
          tester,
          'D',
          repeats: longRepeats,
          initialDelay: const Duration(milliseconds: 400),
        );
        expectFocus(longPageEnd);
      },
    );
  }
}
