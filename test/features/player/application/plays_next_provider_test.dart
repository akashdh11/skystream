import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:skystream/common/data/data_providers.dart';
import 'package:skystream/features/player/application/plays_next_provider.dart';

import '../../../app/support/test_preferences.dart';

void main() {
  test('"Play next episode" is on until it is switched off', () async {
    final preferences = await testPreferences();
    final container = ProviderContainer.test(
      overrides: [preferencesProvider.overrideWithValue(preferences)],
    );
    expect(container.read(playsNextProvider), isTrue);

    final seen = <bool>[];
    container.listen(playsNextProvider, (_, now) => seen.add(now));
    await preferences.set(PrefKeys.playerAutoplayNext, false);
    await pumpEventQueue();
    expect(seen, [false]);
    expect(container.read(playsNextProvider), isFalse);
  });
}
