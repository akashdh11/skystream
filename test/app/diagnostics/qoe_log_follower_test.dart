import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderContainer, ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:skystream/app/app.dart' show SkyStreamApp;
import 'package:skystream/app/diagnostics/qoe_log_follower.dart';
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/features/player/domain/qoe_log.dart' show QoeLog;

import '../support/app_test_overrides.dart' show pumpApp;
import '../support/test_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(() => QoeLog.writeToAppLog = false);

  test('the switch counts while the app runs, whoever changes it', () async {
    final prefs = await testPreferences();
    final container = ProviderContainer(
      overrides: [preferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(container.dispose);
    container.listen(qoeLogFollowerProvider, (_, _) {});
    await prefs.set(PrefKeys.devQoeLog, true);
    await pumpEventQueue();
    expect(QoeLog.writeToAppLog, isTrue);
    await prefs.set(PrefKeys.devQoeLog, null);
    await pumpEventQueue();
    expect(QoeLog.writeToAppLog, isFalse);
  });

  testWidgets("the app's root listens, so it needs no restart", (tester) async {
    await pumpApp(tester);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(SkyStreamApp)),
      listen: false,
    );
    expect(QoeLog.writeToAppLog, isFalse);
    await container.read(preferencesProvider).set(PrefKeys.devQoeLog, true);
    await tester.pump();
    expect(QoeLog.writeToAppLog, isTrue);
  });
}
