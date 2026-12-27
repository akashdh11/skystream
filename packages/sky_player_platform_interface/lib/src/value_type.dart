import 'package:collection/collection.dart';
import 'package:meta/meta.dart';

const _content = DeepCollectionEquality();

/// Makes two values of one class equal when their [fields] are. Lists, sets
/// and maps compare by content.
mixin ValueType {
  /// Every field that makes this value what it is.
  @protected
  List<Object?> get fields;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ValueType &&
          other.runtimeType == runtimeType &&
          _content.equals(other.fields, fields);

  @override
  int get hashCode => Object.hash(runtimeType, _content.hash(fields));
}
