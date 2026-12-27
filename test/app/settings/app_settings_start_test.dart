/// Nothing of Settings is made before Settings opens (contract 1, rule 3).
///
/// Dart makes a top-level `final` once, when it is first read. So this test has
/// a file to itself: any other that reads the tree would have made the rows.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show AppDestination;
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/settings/settings.dart'
    show debugSettingsRowsMade;
import 'package:skystream/features/home/home.dart' show HomeScreen;
import 'package:skystream/features/settings/settings.dart' show SettingsScreen;

import '../support/app_test_overrides.dart';

void main() {
  testWidgets(
    'the app starts on Home without a row of Settings, and makes them '
    'as Settings opens',
    (tester) async {
      await pumpApp(tester, realRouter: true);
      final home = find.byType(HomeScreen);
      expect(home, findsOneWidget);
      expect(debugSettingsRowsMade, 0);

      // What a tap on Settings in the navigation does.
      ProviderScope.containerOf(
        tester.element(home),
        listen: false,
      ).read(appNavigatorProvider).goTab(AppDestination.settings);
      await tester.pumpAndSettle();
      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(debugSettingsRowsMade, isPositive);
    },
  );
}
