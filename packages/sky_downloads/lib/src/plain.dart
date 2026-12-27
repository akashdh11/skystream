import 'package:collection/collection.dart';
import 'package:meta/meta.dart';

const DeepCollectionEquality _equality = DeepCollectionEquality();

/// A value with a plain form: maps, lists, numbers, strings and booleans.
///
/// The plain form goes into a file, and to another isolate, which may be of
/// another engine and share no class with this one. Two values are equal when
/// their plain forms are, so a field that is missing there is a mistake.
///
/// A value holds links, headers, titles or paths. Its text therefore shows only
/// its kind, and what a class that knows better adds to that.
@immutable
abstract mixin class Plain {
  const Plain();

  /// All of it, in maps, lists, numbers, strings and booleans.
  Map<String, Object?> toPlain();

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Plain &&
          other.runtimeType == runtimeType &&
          _equality.equals(other.toPlain(), toPlain());

  @override
  int get hashCode => _equality.hash(toPlain());
}

/// A plain form that isn't the one of the value asked for. It doesn't say what
/// stood there: that could be a link.
final class NotReadable implements Exception {
  const NotReadable();

  @override
  String toString() => 'NotReadable';
}

/// Reads a plain form field by field. What isn't there, or is of another kind,
/// ends as [NotReadable] and never as an error that shows it.
final class PlainReader {
  /// Reads [plain], which has to be a map with names.
  factory PlainReader(Object? plain) {
    if (plain is! Map) throw const NotReadable();
    return PlainReader._(plain);
  }

  const PlainReader._(this._fields);

  final Map<Object?, Object?> _fields;

  /// The field [name], or null when it isn't there.
  T? maybe<T extends Object>(String name) => switch (_fields[name]) {
    null => null,
    final T value => value,
    _ => throw const NotReadable(),
  };

  /// The field [name], which has to be there.
  T read<T extends Object>(String name) =>
      maybe<T>(name) ?? (throw const NotReadable());

  /// The whole number [name], or null when it isn't there. It is never below 0.
  int? maybeCount(String name) {
    final count = maybe<int>(name);
    if (count != null && count < 0) throw const NotReadable();
    return count;
  }

  /// The one of [values] whose name stands in the field [name], or null when
  /// there is no such field.
  E? maybeNamed<E extends Enum>(String name, List<E> values) {
    final text = maybe<String>(name);
    if (text == null) return null;
    return values.firstWhereOrNull((value) => value.name == text) ??
        (throw const NotReadable());
  }

  /// The moment [name], which is kept in milliseconds.
  DateTime? maybeMoment(String name) {
    final at = maybe<int>(name);
    if (at == null) return null;
    if (at.abs() > _lastMoment) throw const NotReadable();
    return DateTime.fromMillisecondsSinceEpoch(at, isUtc: true);
  }

  /// The texts by name in the field [name].
  Map<String, String> texts(String name) {
    final map = read<Map<Object?, Object?>>(name);
    if (map.entries.any((it) => it.key is! String || it.value is! String)) {
      throw const NotReadable();
    }
    return Map.unmodifiable(map.cast<String, String>());
  }

  /// The whole numbers by name in the field [name], none of them below 0. It is
  /// empty when there is no such field.
  Map<String, int> maybeCounts(String name) {
    final map = maybe<Map<Object?, Object?>>(name) ?? const {};
    if (map.entries.any(
      (it) => it.key is! String || !(it.value is int && it.value! as int >= 0),
    )) {
      throw const NotReadable();
    }
    return Map.unmodifiable(map.cast<String, int>());
  }

  /// The names in the list [name], each once.
  Set<String> names(String name) {
    final list = read<List<Object?>>(name);
    if (list.any((it) => it is! String)) throw const NotReadable();
    return Set.unmodifiable(list.cast<String>());
  }

  /// The furthest a [DateTime] goes from 1970, in milliseconds.
  static const int _lastMoment = 8640000000000000;
}

/// [moment] as a plain form keeps it: in milliseconds, without a time zone.
DateTime plainMoment(DateTime moment) => DateTime.fromMillisecondsSinceEpoch(
  moment.millisecondsSinceEpoch,
  isUtc: true,
);
