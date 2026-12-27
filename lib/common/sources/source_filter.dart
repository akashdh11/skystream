/// What a list of links is narrowed with, as data: plain Dart, as `source_row.dart`
/// is.
///
/// @docImport 'package:skystream/common/sources/source_filter_strip.dart';
library;

import 'package:flutter/foundation.dart' show immutable;

/// One chip of a [SourceFilterStrip]. Equal by value.
@immutable
final class SourceFilter {
  const SourceFilter({
    required this.name,
    required this.label,
    this.selected = false,
  });

  /// Its key among the strip's chips, which its stop is named by. No other chip
  /// has it: an add-on gives its id and not its name, since a person can have
  /// one twice. The same chip keeps it for as long as the list is open.
  final String name;

  /// What it says, in the person's language.
  final String label;

  /// Whether it is on.
  final bool selected;

  @override
  bool operator ==(Object other) =>
      other is SourceFilter &&
      other.name == name &&
      other.label == label &&
      other.selected == selected;

  @override
  int get hashCode => Object.hash(name, label, selected);

  @override
  String toString() => 'SourceFilter($name, selected: $selected)';
}
