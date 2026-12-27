import 'package:shared_preferences/shared_preferences.dart';
import 'package:sky_data/sky_data.dart' show LegacyPrefsSource;

/// v2's legacy SharedPreferences store, as the v2 import's `extensions` step
/// reads it, and the copy of the DNS over HTTPS settings
/// (`PrefsDohSettingsStore`).
///
/// It reads v2's legacy store and never writes it; only a reset does
/// ([forgetV2Dns]). The first read opens it, and the plugin keeps the instance;
/// both readers have their turn on the launch after the update, and none later. No value it returns is logged: the values
/// hold repository addresses and keys.
///
/// [get] is the legacy API's untyped `get`, which applies the `flutter.`
/// prefix itself and gives null for a missing key. The typed getters are not
/// used: they throw on a value of another type, and the importer checks every
/// type itself.
final class AppLegacyPrefsSource implements LegacyPrefsSource {
  const AppLegacyPrefsSource();

  @override
  Future<Object?> get(String key) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.get(key);
  }
}

/// Deletes v2's own settings of DNS over HTTPS, for Reset Data (plan 6F, §3): a
/// service's address can be a personal one. Nothing else of v2's is touched.
Future<void> forgetV2Dns() async {
  final prefs = await SharedPreferences.getInstance();
  for (final name in const ['doh_enabled', 'doh_provider', 'doh_custom_url']) {
    if (prefs.containsKey(name)) await prefs.remove(name);
  }
}
