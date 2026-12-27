import 'package:flutter/foundation.dart' show immutable;

/// Where in Settings a page is: its section, and the pages opened from there,
/// written `general` or `app/developer`.
///
/// An address can hold anything, so [tryParse] is the only way to a place, and
/// one that exists is well formed. Whether the tree has a page there is another
/// question, which `SettingsTree.nearest` answers.
@immutable
final class SettingsPlace {
  const SettingsPlace._(this._path);

  /// The place [path] writes, or null when it writes none.
  ///
  /// A place is one to three ids with single slashes between them, each of
  /// lower-case letters, digits and hyphens: a section, a page of it and a page
  /// of that page. Nothing is put right or decoded here: a slash at an end, a
  /// capital, `..` and `%2F` make it no place.
  static SettingsPlace? tryParse(String path) =>
      path.length <= _longest && _shape.hasMatch(path)
      ? SettingsPlace._(path)
      : null;

  /// Well above the longest place there is, and short enough for an address.
  static const int _longest = 100;

  static final RegExp _shape = RegExp(r'^[a-z0-9-]+(?:/[a-z0-9-]+){0,2}$');

  final String _path;

  /// The id of the section.
  String get section => _path.split('/').first;

  /// The ids of the pages opened from the section's own, outermost first. Empty
  /// for the section's own page.
  List<String> get pages => _path.split('/').sublist(1);

  /// The place this one was opened from, or null for a section's own page.
  SettingsPlace? get parent {
    final end = _path.lastIndexOf('/');
    return end < 0 ? null : SettingsPlace._(_path.substring(0, end));
  }

  @override
  bool operator ==(Object other) =>
      other is SettingsPlace && other._path == _path;

  @override
  int get hashCode => _path.hashCode;

  /// The place as [tryParse] reads it.
  @override
  String toString() => _path;
}
