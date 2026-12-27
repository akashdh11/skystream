import 'package:meta/meta.dart';

/// A typed setting: the name it is stored under, and what it reads as when
/// nothing usable is stored.
///
/// [T] carries whether the setting can be absent: `PrefKey<String?>` for a
/// setting with no default, `PrefKey<int>` for one that always reads a value.
@immutable
class PrefKey<T> {
  /// A setting stored under [name] that reads as [defaultValue] by default.
  const PrefKey(this.name, this.defaultValue);

  /// The name the value is stored under. A v2 setting keeps its v2 name.
  final String name;

  /// What the key reads as when nothing usable is stored under [name].
  final T defaultValue;

  /// Whether the setting can hold [value]: one from elsewhere may be anything.
  bool fits(Object value) => value is T;
}
