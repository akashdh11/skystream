import 'dart:convert';
import 'dart:io';
import 'dart:typed_data' show Uint8List;

/// Texts by name, kept apart from the settings: what `SecretCopies` has its
/// copies in where they don't lie among those.
abstract interface class CopiesShelf {
  /// The names of all that is there, and of other things too, maybe.
  Iterable<String> get names;

  /// The text of [name], or null when there is none.
  String? operator [](String name);

  /// Makes [text] the text of [name], or takes it away for null. After one that
  /// failed, the next launch finds what was there before.
  Future<void> put(String name, String? text);
}

/// A [CopiesShelf] in one small file, which only this class reads and writes.
///
/// **A change is on the disk when [put] has ended,** and it is there whole or
/// not at all: the texts go into a second file, that is flushed, and then it
/// takes the first one's name. An app killed at any moment finds the old texts
/// or the new ones. (Without power, the system may lose the last seconds of any
/// app's changes, this one's too.)
///
/// **What it shows is what the file holds,** so a change that failed is never
/// seen.
///
/// Open a file once and share the object: two of them wouldn't see each other's
/// changes.
final class CopiesFile implements CopiesShelf {
  CopiesFile._(this._file, this._texts);

  /// Reads [file]. One that isn't there, or that holds no texts, is an empty
  /// one: what broke it is no text anybody could still use. It fails where the
  /// disk does.
  ///
  /// A change that was cut off leaves its second file behind, texts and all. It
  /// goes here: the next change may never come.
  static Future<CopiesFile> open(File file) async {
    try {
      await _nextTo(file).delete();
    } on FileSystemException {
      // Most often there is none. One that stays is replaced by the next change.
    }
    final Uint8List bytes;
    try {
      bytes = await file.readAsBytes();
    } on PathNotFoundException {
      return CopiesFile._(file, const {});
    }
    return CopiesFile._(file, _textsIn(bytes));
  }

  static Map<String, String> _textsIn(Uint8List bytes) {
    try {
      if (jsonDecode(utf8.decode(bytes)) case final Map<String, Object?> all) {
        return {
          for (final MapEntry(:key, :value) in all.entries)
            if (value is String) key: value,
        };
      }
    } on FormatException {
      // Said on [open].
    }
    return const {};
  }

  /// Where a change to [file] is written before it takes its name.
  static File _nextTo(File file) => File('${file.path}.new');

  final File _file;

  /// What the file holds. A change makes a new map.
  Map<String, String> _texts;

  /// The change that was asked for last, which the next one waits for.
  Future<void> _last = Future.value();

  @override
  Iterable<String> get names => _texts.keys;

  @override
  String? operator [](String name) => _texts[name];

  @override
  Future<void> put(String name, String? text) {
    final change = _last.then((_) => _change(name, text));
    // The next change goes ahead after one that failed.
    _last = change.catchError((Object _) {});
    return change;
  }

  Future<void> _change(String name, String? text) async {
    if (_texts[name] == text) return;
    final texts = {..._texts}..remove(name);
    if (text != null) texts[name] = text;
    await _file.parent.create();
    final next = _nextTo(_file);
    await next.writeAsString(jsonEncode(texts), flush: true);
    await next.rename(_file.path);
    _texts = texts;
  }
}
