import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:skystream/common/data/data_providers.dart';
import 'package:skystream/features/player/application/subtitle_languages_provider.dart';

import '../../../app/support/test_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    "Auto is the app's language and then English, and a picked one is alone",
    () async {
      final preferences = await testPreferences({'language': 'hi'});
      final container = ProviderContainer.test(
        overrides: [preferencesProvider.overrideWithValue(preferences)],
      );
      final seen = <List<String>>[];
      container.listen(
        subtitleLanguagesProvider,
        (_, now) => seen.add(now),
        fireImmediately: true,
      );
      await preferences.set(PrefKeys.playerSubtitleLanguage, 'fr');
      await pumpEventQueue();
      expect(seen, [
        ['hi', 'en'],
        ['fr'],
      ]);
    },
  );
}
