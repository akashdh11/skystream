// Backlog g25(a): `AppLocale` with no binding. This file holds plain tests
// only, so no test in it initialises a binding: `testWidgets` would, for every
// test after it in the file.
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_riverpod/misc.dart' show ProviderException;
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/l10n/app_locale.dart';

import '../../app/support/test_preferences.dart';

void main() {
  test('with no binding, building it fails once, before it listens to the '
      'saved language', () async {
    final prefs = await testPreferences({'language': 'hi'});
    final container = ProviderContainer(
      overrides: [preferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(container.dispose);
    expect(
      () => container.read(appLocaleProvider),
      throwsA(isA<ProviderException>()),
    );
    // A subscription made before the binding was read would be told the saved
    // language now, read the binding, and fail outside the test's reach: the
    // test would fail with that uncaught error.
    await Future<void>.delayed(Duration.zero);
    await prefs.setRaw('language', 'kn');
    await Future<void>.delayed(Duration.zero);
  });
}
