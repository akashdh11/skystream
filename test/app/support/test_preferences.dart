import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:sky_data/sky_data.dart' show Preferences;

/// The app's [Preferences] over memory, holding [values] as a platform hands
/// them back: each under the name it is stored by, such as
/// `{'language': 'hi', 'always_on_top': true}`.
///
/// It sets `SharedPreferencesAsyncPlatform.instance` to a new in-memory store
/// and opens [Preferences] over it, so a test touches no disk and no plugin.
/// Each call makes a store of its own: [Preferences] keeps the platform that was
/// set when it was opened, so a later call leaves an earlier store as it was.
///
/// The store outlives the test: `SharedPreferencesAsyncPlatform.instance` stays
/// set to it, so a later test that calls `Preferences.open()` itself reads these
/// values. Open the preferences through this function in every test.
///
/// The map is copied, so the const default is fine and a test may reuse its map.
/// Hand the result to the code under test through
/// `preferencesProvider.overrideWithValue`.
Future<Preferences> testPreferences([Map<String, Object> values = const {}]) {
  SharedPreferencesAsyncPlatform.instance =
      InMemorySharedPreferencesAsync.withData(values);
  return Preferences.open();
}
