import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:skystream/common/data/data_providers.dart';
import 'package:skystream/common/settings/settings.dart'
    show SettingValue, SettingsReader;
import 'package:window_manager/window_manager.dart' show windowManager;

part 'window_state.g.dart';

/// Whether the window stays above all others (Stay on Top), as it is saved in
/// [PrefKeys.alwaysOnTop]. The macOS Window menu names its item by it and flips
/// it with [toggle].
///
/// It reads the preferences' cache when it is built, and then follows
/// `Preferences.watch`, so a setting written by anyone else shows at once. The
/// v2 import writes its settings that way, after the first frame, and putting
/// the window to them is `restoreWindowState`'s job (`desktop_window.dart`),
/// which start-up calls with what was saved and again once the import is done.
///
/// It holds what is saved, and does not ask the window how it stands. Once
/// `restoreWindowState` has put the window to what was saved, nothing moves it
/// but [toggle], so the two agree: the macOS menu calls it, and so do the title
/// bar's pin on Windows and Linux, which the app's chain hands this (the final
/// review's Declined 4), and the row in Settings ([StayOnTop]).
@Riverpod(keepAlive: true)
class AlwaysOnTop extends _$AlwaysOnTop {
  @override
  bool build() {
    final prefs = ref.watch(preferencesProvider);
    // `watch` hands over the current value first, which is what `build` returns,
    // and a state equal to the last notifies nobody.
    final changes = prefs
        .watch(PrefKeys.alwaysOnTop)
        .listen((saved) => state = saved);
    ref.onDispose(changes.cancel);
    return prefs.peek(PrefKeys.alwaysOnTop);
  }

  /// Turns Stay on Top on when it is off and off when it is on: the window is
  /// asked first, and then the choice is saved.
  ///
  /// The window goes first so that one that refuses is not saved as pinned: the
  /// error reaches the caller, nothing is written, and the menu goes on offering
  /// what the window can do. If the write fails after the window has moved, the
  /// menu shows the new state all the same, because the preferences' cache takes
  /// a value before the platform does, and that is where the window is. The
  /// error reaches the caller, and the old value comes back at the next launch.
  ///
  /// Presses that overlap read the state as it was before them: a second press
  /// that comes before the first has finished asks for the same change, so two
  /// quick presses pin the window once rather than pinning and letting go.
  Future<void> toggle() async {
    final prefs = ref.read(preferencesProvider);
    final pinned = !state;
    await windowManager.setAlwaysOnTop(pinned);
    await prefs.set(PrefKeys.alwaysOnTop, pinned);
  }
}

/// Stay on Top as a setting: a save moves the window first, as the pin does.
final class StayOnTop extends SettingValue<bool> {
  const StayOnTop();

  @override
  ProviderListenable<bool> get current => alwaysOnTopProvider;

  @override
  bool get initial => PrefKeys.alwaysOnTop.defaultValue;

  @override
  Set<String> get names => {PrefKeys.alwaysOnTop.name};

  @override
  Future<void> save(SettingsReader read, bool value) async {
    if (read(alwaysOnTopProvider) == value) return;
    await read(alwaysOnTopProvider.notifier).toggle();
  }
}
