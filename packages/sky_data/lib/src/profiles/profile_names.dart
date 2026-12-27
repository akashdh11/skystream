import '../db/app_database.dart' show kDatabaseFileName;
import 'profile.dart';

/// Where a profile's own things lie. The first one's have the names that they had
/// before there were profiles; another one's have its id in them.
abstract final class ProfileNames {
  static const String _mark = 'profile.';
  static final RegExp _id = RegExp(r'^[0-9a-f]{32}$');
  static final RegExp _file = RegExp(r'^skystream-([0-9a-f]{32})\.db');

  /// Whether [text] is a profile's id. It becomes a part of a file's name, so
  /// nothing else ever gets there.
  static bool isId(String text) =>
      text == Profile.firstId || _id.hasMatch(text);

  /// The name of the profile's file in the application support directory.
  static String file(String id) => id == Profile.firstId
      ? kDatabaseFileName
      : 'skystream-${_checked(id)}.db';

  /// Whose the file [name] is, or what SQLite has put beside it: null for any
  /// other file, and for the first one's.
  static String? ofFile(String name) => _file.firstMatch(name)?.group(1);

  /// The name under which the settings or the secure store have the profile's own
  /// [name].
  static String own(String id, String name) =>
      id == Profile.firstId ? name : '$_mark${_checked(id)}.$name';

  /// Whose [stored] is, and its name there: the first one's for a name without a
  /// mark.
  static ({String profile, String name}) read(String stored) {
    if (stored.startsWith(_mark)) {
      final end = stored.indexOf('.', _mark.length);
      final id = end < 0 ? '' : stored.substring(_mark.length, end);
      if (_id.hasMatch(id)) {
        return (profile: id, name: stored.substring(end + 1));
      }
    }
    return (profile: Profile.firstId, name: stored);
  }

  static String _checked(String id) =>
      isId(id) ? id : throw ArgumentError('This is no id of a profile');
}
