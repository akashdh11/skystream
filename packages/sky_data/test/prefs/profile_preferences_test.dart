import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:sky_data/sky_data.dart';

const _maya = '0123456789abcdef0123456789abcdef';

void main() {
  test('changesOf tells of the profile\'s own settings and of everybody\'s, '
      'and of no other', () async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    final device = await Preferences.open();
    final maya = device.of(_maya);
    const keys = [PrefKeys.partyName, PrefKeys.playerSubSize];
    final heard = <String>[];
    for (final (whose, settings) in [('first', device), ('maya', maya)]) {
      final changes = settings
          .changesOf(keys)
          .listen((_) => heard.add('$whose ${settings.peek(keys.first)}'));
      addTearDown(changes.cancel);
    }
    await pumpEventQueue();
    expect(heard, isEmpty, reason: 'nothing before the first change');

    // As the sync writes it, under the settings and by the stored name.
    await device.setRaw(ProfileNames.own(_maya, 'party_name'), 'Maya');
    await pumpEventQueue();
    expect(heard, ['maya Maya']);

    heard.clear();
    await device.set(PrefKeys.partyName, 'Noor');
    await maya.set(PrefKeys.playerSubSize, 30);
    await maya.set(PrefKeys.skipFiller, true);
    await pumpEventQueue();
    expect(heard, ['first Noor', 'first Noor', 'maya Maya']);
  });

  test('changesOf has told of a write before whoever waits for it goes '
      'on', () async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    final settings = await Preferences.open();
    var size = settings.peek(PrefKeys.playerSubSize);
    final changes = settings
        .changesOf([PrefKeys.playerSubSize])
        .listen((_) => size = settings.peek(PrefKeys.playerSubSize));
    addTearDown(changes.cancel);
    await settings.set(PrefKeys.playerSubSize, 30);
    expect(size, 30);
  });
}
