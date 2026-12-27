import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show AppDestination;
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:skystream/common/data/data_providers.dart';

part 'default_home_from_prefs.g.dart';

/// The Default Home Screen tab as the preferences hold it
/// ([PrefKeys.defaultHomeScreen]), kept up to date: what start-up gives
/// `defaultHomeDestinationProvider` (1G Ruling 4).
///
/// It reads the preferences' cache when it is built, and then follows
/// `Preferences.watch`, so a choice written by anyone else shows at once: the
/// Settings screen's, and the v2 import's, which writes the saved choice after
/// the first frame. The shell watches the default tab, so a read made once, at
/// start-up, would go stale (decision 123; 1E Ruling 59).
///
/// A saved route that names no tab, or a page under one, is that tab or Home,
/// as [AppDestination.fromPath] reads it.
@Riverpod(keepAlive: true)
class DefaultHomeFromPrefs extends _$DefaultHomeFromPrefs {
  @override
  AppDestination build() {
    final prefs = ref.watch(preferencesProvider);
    // `watch` hands over the current value first, which is what `build`
    // returns, and a state equal to the last notifies nobody.
    final changes = prefs
        .watch(PrefKeys.defaultHomeScreen)
        .listen((path) => state = AppDestination.fromPath(path));
    ref.onDispose(changes.cancel);
    return AppDestination.fromPath(prefs.peek(PrefKeys.defaultHomeScreen));
  }
}
