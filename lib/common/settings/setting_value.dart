import 'package:flutter/foundation.dart' show nonVirtual;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderListenableSelect;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_data/sky_data.dart' show PrefKey;
import 'package:skystream/common/data/data_providers.dart';
import 'package:skystream/common/settings/setting_editor.dart'
    show settingShownProvider;

part 'setting_value.g.dart';

/// Reads a provider once, as `ref.read` does: what a save is given.
typedef SettingsReader = T Function<T>(ProviderListenable<T> provider);

/// What a settings row shows and saves (contract 1).
///
/// It is the row's only way to a setting, so a row neither knows where its
/// value is kept nor acts on it: whoever uses the setting follows it by itself.
/// Most settings are one stored preference, which is a [PrefValue], or a
/// [MappedPref] when the row offers something else than what is stored. A
/// setting kept in another way has a class of its own, which extends this one:
/// what is added here later comes with a default, and breaks nobody's class.
///
/// A setting is one object, such as a top-level `final` or a `const`: what is
/// being set is kept by it ([shown]), so a second object for the same setting
/// wouldn't hear of it before it is saved.
abstract base class SettingValue<T> {
  /// Nothing to keep here: a value is where its class says.
  const SettingValue();

  /// The value as it stands, for whoever uses the setting. Settings itself, its
  /// rows, their conditions and their previews, read [shown].
  ///
  /// It is there in the first read, never "loading", and follows every change,
  /// whoever makes it. A value equal to the last one is not told again.
  ProviderListenable<T> get current;

  /// The value as Settings shows it: the one that somebody is setting now, from
  /// the press on, and else [current].
  @nonVirtual
  ProviderListenable<T> get shown => settingShownProvider<T>(this);

  /// The value while nobody has picked one.
  T get initial;

  /// The names it writes in the store. Saves that write one name take turns.
  Set<String> get names;

  /// Those of its [names] that another setting shown beside it writes too, as a
  /// colour and its opacity do that are stored as one number. The tree's check
  /// compares them: two rows that write one name must not be shown together,
  /// unless both of them say so here.
  ///
  /// Such a setting reads the rest of what is stored as it saves, and leaves it
  /// as it was.
  Set<String> get shared => const {};

  /// Keeps [value]. The returned future fails when it could not be kept.
  ///
  /// When it ends well, [current] has [value], or hears of it in the same turn.
  /// The row shows [current] again from then on: with one that hears of it later
  /// the value before would flash.
  Future<void> save(SettingsReader read, T value);
}

/// A stored preference as it is.
final class PrefValue<T> extends SettingValue<T> {
  /// The value stored under [key].
  const PrefValue(this.key);

  /// The preference it reads and writes.
  final PrefKey<T> key;

  @override
  ProviderListenable<T> get current => storedPrefProvider(key);

  @override
  T get initial => key.defaultValue;

  @override
  Set<String> get names => {key.name};

  @override
  Future<void> save(SettingsReader read, T value) => _store(read, key, value);
}

/// A stored preference read as something else: a stored path as a tab, say, or
/// a missing entry as off.
///
/// A stored text that `decode` knows only roughly stays as it is until somebody
/// picks: reading writes nothing.
final class MappedPref<S, T> extends SettingValue<T> {
  /// The value stored under [key], read with [decode] and written with
  /// [encode].
  const MappedPref(
    this.key, {
    required T Function(S stored) decode,
    required S Function(T value) encode,
  }) : _decode = decode,
       _encode = encode;

  /// The preference it reads and writes.
  final PrefKey<S> key;

  final T Function(S stored) _decode;
  final S Function(T value) _encode;

  @override
  ProviderListenable<T> get current => storedPrefProvider(key).select(_decode);

  @override
  T get initial => _decode(key.defaultValue);

  @override
  Set<String> get names => {key.name};

  @override
  Future<void> save(SettingsReader read, T value) async =>
      _store(read, key, _encode(value));
}

/// Stores [value] under [key]. Whatever goes wrong, the preferences not being
/// open included, fails the returned future.
Future<void> _store<S>(SettingsReader read, PrefKey<S> key, S value) async {
  await read(preferencesProvider).set(key, value);
}

/// The value stored under [key], kept up to date.
///
/// It reads the preferences' cache when it is built and then follows
/// `Preferences.watch`, as the app's locale and its start tab do, so a value
/// written by anyone shows at once. Nothing keeps it alive: when the last row
/// that shows it is gone, it is gone too, and its subscription with it.
@riverpod
class StoredPref<T> extends _$StoredPref<T> {
  @override
  T build(PrefKey<T> key) {
    final prefs = ref.watch(preferencesProvider);
    // `watch` hands over the current value first, which is what `build`
    // returns, and a state equal to the last notifies nobody.
    final changes = prefs.watch(key).listen((value) => state = value);
    ref.onDispose(changes.cancel);
    return prefs.peek(key);
  }
}
