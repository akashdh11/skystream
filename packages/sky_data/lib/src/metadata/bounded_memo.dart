import 'dart:collection' show LinkedHashMap;

import 'package:clock/clock.dart';

/// What a string weighs in a [BoundedMemo]'s bytes: 16 for the object, and two
/// for each of its UTF-16 code units, whatever the script; 0 for null.
///
/// Dart gives no object's size, so this is an estimate that errs safe: the VM
/// keeps a Latin string at one byte a character (plan 3A, Ruling 3A-9).
int stringWeight(String? s) => s == null ? 0 : 16 + 2 * s.length;

/// What a list of [length] elements weighs: 32 for the list, and 8 for each
/// element's reference. What the elements themselves weigh is counted apart.
int listWeight(int length) => 32 + 8 * length;

/// What an object weighs before its strings and lists. A model a memo keeps
/// weighs this, plus its strings' [stringWeight] and its lists' [listWeight].
const int objectWeight = 64;

/// A cache in memory, bounded by entries, by bytes and by age: the one form of
/// every in-memory cache the metadata clients keep (Rulings 3A-9, 3A-11; D7).
///
/// - **A store** replaces any value under its key, then drops the least
///   recently used entries until there are no more than `maxEntries` and they
///   weigh no more than `maxBytes`. A value that, with its key, weighs more
///   than `maxEntryBytes` alone, which is `maxBytes` unless given, is not kept,
///   and the older value under its key goes: one large value doesn't push out
///   all the others.
/// - **A hit** makes its entry the most recently used.
/// - **Age** counts from the store, read from `clock.now()`, and a hit keeps
///   it: an entry is gone `maxAge` after it was stored, read or not. One
///   stored after the clock's reading, by a clock since set back, is gone
///   too, so a clock that ran ahead keeps nothing longer.
/// - **What an entry weighs** is its key's [stringWeight] and `weigh`'s
///   reading of its value.
///
/// [length], [bytes] and every bound leave out an entry past its age.
///
/// A client empties its memos with [clear] at `MemoryPressureLevel.critical`,
/// and keeps them at `background` (Ruling 3A-11).
final class BoundedMemo<V extends Object> {
  BoundedMemo({
    required this._maxEntries,
    required this._maxBytes,
    required this._maxAge,
    required this._weigh,
    int? maxEntryBytes,
  }) : _maxEntryBytes = maxEntryBytes ?? _maxBytes;

  final int _maxEntries;
  final int _maxBytes;
  final int _maxEntryBytes;
  final Duration _maxAge;
  final int Function(V value) _weigh;

  /// The entries, the least recently used first.
  final LinkedHashMap<String, _Entry<V>> _entries = LinkedHashMap();

  /// What [_entries] weigh together.
  int _bytes = 0;

  /// The value under [key], or null when there is none or it is past its age,
  /// which drops it. A hit becomes the most recently used, its age kept.
  V? operator [](String key) {
    final entry = _entries.remove(key);
    if (entry == null) return null;
    if (_isPastAge(entry, clock.now())) {
      _bytes -= entry.weight;
      return null;
    }
    _entries[key] = entry;
    return entry.value;
  }

  /// Keeps [value] under [key], in place of any value there, unless it weighs
  /// more than one entry may; then drops the least recently used entries until
  /// the rest are within the bounds.
  void operator []=(String key, V value) {
    final weight = stringWeight(key) + _weigh(value);
    final now = clock.now();
    final replaced = _entries.remove(key);
    if (replaced != null) _bytes -= replaced.weight;
    _dropPastAge(now);
    if (weight > _maxEntryBytes) return;
    _entries[key] = _Entry(value, weight, now);
    _bytes += weight;
    while (_entries.isNotEmpty &&
        (_entries.length > _maxEntries || _bytes > _maxBytes)) {
      final oldest = _entries.keys.first;
      _bytes -= _entries.remove(oldest)!.weight;
    }
  }

  /// Drops every entry.
  void clear() {
    _entries.clear();
    _bytes = 0;
  }

  /// How many entries the memo keeps, none past its age.
  int get length {
    _dropPastAge(clock.now());
    return _entries.length;
  }

  /// What the entries the memo keeps weigh together, none past its age.
  int get bytes {
    _dropPastAge(clock.now());
    return _bytes;
  }

  /// Whether [entry] is past its age at [now]: `maxAge` or more after it was
  /// stored, or stored after [now], while the clock ran ahead of a time it
  /// was since set back to (plan 3A, Ruling 3A-58). An entry read at the
  /// instant it was stored is fresh.
  bool _isPastAge(_Entry<V> entry, DateTime now) =>
      now.isBefore(entry.storedAt) || now.difference(entry.storedAt) >= _maxAge;

  /// Drops every entry past its age at [now]. Order of use is not order of
  /// age, since a hit keeps its age, so every entry is read.
  void _dropPastAge(DateTime now) {
    final pastAge = [
      for (final MapEntry(:key, :value) in _entries.entries)
        if (_isPastAge(value, now)) key,
    ];
    for (final key in pastAge) {
      _bytes -= _entries.remove(key)!.weight;
    }
  }
}

/// A value a [BoundedMemo] keeps, with what it weighs and when it was stored.
final class _Entry<V> {
  const _Entry(this.value, this.weight, this.storedAt);

  final V value;
  final int weight;
  final DateTime storedAt;
}
