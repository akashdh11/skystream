import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderListenableSelect;
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:skystream/common/settings/settings.dart'
    show PrefValue, SettingValue, SettingsReader;
import 'package:skystream/features/settings/presentation/player_settings_provider.dart'
    show PlayerSettings, PlayerSettingsNotifier, playerSettingsProvider;

/// One of the player's settings, for a row of Settings (6B-R1).
///
/// `playerSettingsProvider` keeps them all, for the player and its own panels.
/// So a value picked in either place shows in the other at once, and is stored
/// under the name and in the form that v2 gave it.
///
/// As with [PrefValue], a value that the disk refuses is in force until the app
/// closes.
final class PlayerSettingValue<T> extends SettingValue<T> {
  /// The setting that is stored as [name], read with [of] and written with
  /// [save].
  const PlayerSettingValue(
    this.name, {
    this.isShared = false,
    required T Function(PlayerSettings settings) of,
    required Future<void> Function(PlayerSettingsNotifier settings, T value)
    save,
  }) : _of = of,
       _save = save;

  /// Its name in the store.
  final String name;

  /// Whether another setting shown beside it writes [name] too ([shared]).
  final bool isShared;

  final T Function(PlayerSettings settings) _of;
  final Future<void> Function(PlayerSettingsNotifier settings, T value) _save;

  static const _defaults = PlayerSettings();

  @override
  ProviderListenable<T> get current => playerSettingsProvider.select(
    (settings) => _of(settings.value ?? _defaults),
  );

  @override
  T get initial => _of(_defaults);

  @override
  Set<String> get names => {name};

  @override
  Set<String> get shared => isShared ? {name} : const {};

  @override
  Future<void> save(SettingsReader read, T value) =>
      _save(read(playerSettingsProvider.notifier), value);
}
