import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:path/path.dart' as p;
import 'package:shared_preferences_linux/shared_preferences_linux.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';
import 'package:shared_preferences_windows/shared_preferences_windows.dart';

/// The store under `Preferences` on Windows and Linux, where all settings lie in
/// one file, in place of the plugins' own.
///
/// **The plugins write that file over itself,** with every change: they empty it
/// and then fill it, and say nothing when they can't. A full disk or a power cut
/// leaves it empty or torn. An empty one is an app without a single setting at
/// the next start, and a torn one is an app that doesn't start any more.
///
/// **This one always leaves a whole file:** a change goes into a new file beside
/// it, which takes its place only once the disk has all of it. A change that
/// can't be saved fails, as on every other system, and the file stays as it was;
/// the next one that can be saved takes it along. Changes that are asked for at
/// once are saved at once, all of them or none.
///
/// The files and what is in them are the plugins': a build without this store
/// reads them, and this one reads theirs. The new file is gone again but after a
/// cut, and may then hold what the other holds, sign-ins too: whoever deletes the
/// one deletes both ([newEnding]).
final class SettingsFileStore extends SharedPreferencesAsyncPlatform {
  /// A store of the files in the folder that [_folder] names.
  SettingsFileStore(this._folder);

  /// What the name of the new file has behind that of the one it replaces.
  static const newEnding = '.new';

  /// Puts it in the plugin's place on Windows and Linux, and does nothing on
  /// other systems. [folder] is the app's support folder, where the plugins have
  /// their files. Whoever opens the settings calls it first, and again for a new
  /// attempt after one that failed.
  ///
  /// One that has read a file stays: two would each save what they know of it,
  /// and lose what the other one saved. But a file that was deleted since, by a
  /// reset, is read anew, or what was in it would come back.
  static void useHere(Future<Directory> Function() folder) {
    if (defaultTargetPlatform
        case TargetPlatform.windows || TargetPlatform.linux) {
      final present = SharedPreferencesAsyncPlatform.instance;
      if (present is SettingsFileStore && present._hasFile) return;
      SharedPreferencesAsyncPlatform.instance = SettingsFileStore(folder);
    }
  }

  /// Whether it is in place, and saves changes that are asked for at once as one.
  static bool get isInUse =>
      SharedPreferencesAsyncPlatform.instance is SettingsFileStore;

  final Future<Directory> Function() _folder;
  final Map<String, Future<_SettingsFile>> _files = {};
  final List<_SettingsFile> _opened = [];

  bool get _hasFile => _opened.any((it) => it.isThere);

  Future<_SettingsFile> _at(SharedPreferencesOptions options) {
    final name = switch (options) {
      SharedPreferencesLinuxOptions(:final fileName) ||
      SharedPreferencesWindowsOptions(:final fileName) => fileName,
      _ => const SharedPreferencesLinuxOptions().fileName,
    };
    return _files[name] ??= () async {
      final folder = await _folder();
      final file = _SettingsFile.open(File(p.join(folder.path, '$name.json')));
      _opened.add(file);
      return file;
    }();
  }

  Future<void> _set(
    String key,
    Object value,
    SharedPreferencesOptions options,
  ) async => (await _at(options)).change((values) => values[key] = value);

  Future<T?> _get<T>(String key, SharedPreferencesOptions options) async =>
      (await _at(options)).values[key] as T?;

  @override
  Future<void> setString(
    String key,
    String value,
    SharedPreferencesOptions options,
  ) => _set(key, value, options);

  @override
  Future<void> setBool(
    String key,
    bool value,
    SharedPreferencesOptions options,
  ) => _set(key, value, options);

  @override
  Future<void> setDouble(
    String key,
    double value,
    SharedPreferencesOptions options,
  ) async {
    // JSON has no word for these, so with one of them no change could be saved.
    if (!value.isFinite) throw ArgumentError.value(value, key, 'Not finite');
    await _set(key, value, options);
  }

  @override
  Future<void> setInt(
    String key,
    int value,
    SharedPreferencesOptions options,
  ) => _set(key, value, options);

  @override
  Future<void> setStringList(
    String key,
    List<String> value,
    SharedPreferencesOptions options,
  ) => _set(key, List.of(value), options);

  @override
  Future<String?> getString(String key, SharedPreferencesOptions options) =>
      _get(key, options);

  @override
  Future<bool?> getBool(String key, SharedPreferencesOptions options) =>
      _get(key, options);

  @override
  Future<double?> getDouble(String key, SharedPreferencesOptions options) =>
      _get(key, options);

  @override
  Future<int?> getInt(String key, SharedPreferencesOptions options) =>
      _get(key, options);

  @override
  Future<List<String>?> getStringList(
    String key,
    SharedPreferencesOptions options,
  ) async => (await _get<List<Object?>>(key, options))?.cast<String>().toList();

  @override
  Future<Map<String, Object>> getPreferences(
    GetPreferencesParameters parameters,
    SharedPreferencesOptions options,
  ) async {
    final only = parameters.filter.allowList;
    final values = (await _at(options)).values;
    return {
      for (final MapEntry(:key, :value) in values.entries)
        if (only?.contains(key) ?? true) key: value,
    };
  }

  @override
  Future<Set<String>> getKeys(
    GetPreferencesParameters parameters,
    SharedPreferencesOptions options,
  ) async => (await getPreferences(parameters, options)).keys.toSet();

  @override
  Future<void> clear(
    ClearPreferencesParameters parameters,
    SharedPreferencesOptions options,
  ) async {
    final only = parameters.filter.allowList;
    await (await _at(options)).change(
      (values) => values.removeWhere((key, _) => only?.contains(key) ?? true),
    );
  }
}

/// One file of settings: [values] is what is in it, and what couldn't be saved
/// yet.
///
/// A save doesn't hold the app up: on a slow disk it takes as long as several
/// pictures of an animation. So the app waits for the last one before it ends
/// (`Preferences.saved`).
final class _SettingsFile {
  _SettingsFile._(this._file, this.values);

  /// Opens [file], or what a cut left of it: the new one beside it, when only
  /// that is whole. One that is damaged past reading counts for none, as an app
  /// without its settings is better than no app. It fails when the system refuses
  /// the read: then nobody knows what is in it, and it must not be written over.
  factory _SettingsFile.open(File file) {
    file.parent.createSync(recursive: true);
    if (_whole(file) case final values?) return _SettingsFile._(file, values);
    final besides = _besides(file);
    final values = _whole(besides);
    if (values != null) {
      // The next save would write over the one whole copy there is.
      try {
        besides.renameSync(file.path);
      } on FileSystemException {
        // Somebody has the other one open. It stays the one that is read.
      }
    }
    return _SettingsFile._(file, values ?? {});
  }

  final File _file;
  final Map<String, Object> values;

  /// The save that takes the next change along: it hasn't begun.
  Future<void>? _next;

  /// The last save that was asked for. One waits for the other.
  Future<void> _last = Future.value();

  bool get isThere => _file.existsSync();

  static File _besides(File file) =>
      File('${file.path}${SettingsFileStore.newEnding}');

  /// What is in [file], or null when it isn't there or isn't whole.
  static Map<String, Object>? _whole(File file) {
    if (!file.existsSync()) return null;
    try {
      return switch (jsonDecode(utf8.decode(file.readAsBytesSync()))) {
        final Map<String, Object?> values => {
          for (final MapEntry(:key, :value) in values.entries) key: ?value,
        },
        _ => null,
      };
    } on FormatException {
      return null;
    }
  }

  /// Makes the change that [edit] is, and saves it, with all that is changed
  /// before the save begins.
  Future<void> change(void Function(Map<String, Object> values) edit) {
    edit(values);
    return _next ??= _last = _saveAfter(_last);
  }

  Future<void> _saveAfter(Future<void> last) async {
    // Whoever asked for that one hears of its failure.
    await last.then<void>((_) {}, onError: (Object _) {});
    _next = null;
    final text = jsonEncode(values);
    final besides = _besides(_file);
    try {
      await besides.writeAsString(text, flush: true);
    } on FileSystemException {
      await _deleteIfThere(besides); // The room it took is needed.
      rethrow;
    }
    try {
      await besides.rename(_file.path);
    } on FileSystemException {
      // On Windows somebody else may have the old one open, a virus scanner for
      // one. Should this be cut off, or fail, the new one is the whole one.
      await _file.writeAsString(text, flush: true);
      await _deleteIfThere(besides);
    }
  }

  static Future<void> _deleteIfThere(File file) async {
    try {
      await file.delete();
    } on FileSystemException {
      // It isn't there, or can't be deleted. The next change writes it anew.
    }
  }
}
