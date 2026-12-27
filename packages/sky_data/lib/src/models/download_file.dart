import 'dart:convert';

import 'package:meta/meta.dart';
import 'package:path/path.dart' as p;

/// The folder a [DownloadFile]'s path starts from when it is no full path.
///
/// The names are stored with each download, so a value is never renamed.
enum DownloadRoot {
  /// The app's own Documents folder on iOS. Its full path has another
  /// container in it after every update of the app, so a path that held it
  /// would point nowhere.
  documents,
}

/// Where a saved file is: a full path, or a path below [root].
@immutable
final class DownloadFile {
  /// The file at [path], which is a full one unless there is a [root].
  const DownloadFile(this.path, {this.root});

  /// The file at the full path [path], written the one way the platform has for
  /// it, so that two downloads of one file have equal ones. On iOS give the
  /// app's Documents folder as [documents]: a file inside it is kept relative to
  /// it, any other one by its full path. [context] is the way paths are written,
  /// the platform's unless a test gives another.
  factory DownloadFile.at(
    String path, {
    String? documents,
    p.Context? context,
  }) {
    final paths = context ?? p.context;
    return documents != null && paths.isWithin(documents, path)
        ? DownloadFile(
            paths.relative(path, from: documents),
            root: DownloadRoot.documents,
          )
        : DownloadFile(paths.normalize(path));
  }

  final String path;

  /// The folder [path] starts from, or null when it is a full path.
  final DownloadRoot? root;

  /// The full path of the file today, the other way round of
  /// [DownloadFile.at], with [documents] and [context] as there. Null when it
  /// starts from a folder that this system doesn't have.
  String? fullPath({String? documents, p.Context? context}) => switch (root) {
    null => path,
    DownloadRoot.documents when documents == null => null,
    DownloadRoot.documents => (context ?? p.context).join(documents!, path),
  };

  @override
  bool operator ==(Object other) =>
      other is DownloadFile && other.path == path && other.root == root;

  @override
  int get hashCode => Object.hash(path, root);

  @override
  String toString() => root == null ? path : '<${root!.name}>/$path';
}

/// Where [path] lies in the app's Documents folder on iOS as it is today, in
/// [documents], or null when it is in none of the app's own.
///
/// iOS gives the app another container with each update and brings its files
/// along. So a path that was written down before means the same place in today's,
/// also that of the Documents folder itself.
String? inDocumentsOfToday(String path, {required String documents}) {
  final whole = p.posix.normalize(path);
  if (whole == documents || p.posix.isWithin(documents, whole)) return whole;
  final inside = _anyDocuments.firstMatch(whole);
  return inside == null ? null : p.posix.join(documents, inside[1] ?? '');
}

final RegExp _anyDocuments = RegExp(
  r'/Containers/Data/Application/[^/]+/Documents(?:/(.+))?$',
);

/// A file that belongs to a download and goes with it, as its subtitles do.
@immutable
final class DownloadSideFile {
  const DownloadSideFile({required this.file, required this.label, this.lang});

  final DownloadFile file;

  /// Its name in the player's list, as `SubtitleFile.label` is.
  final String label;

  /// Its language, or null when that is unknown.
  final String? lang;

  @override
  bool operator ==(Object other) =>
      other is DownloadSideFile &&
      other.file == file &&
      other.label == label &&
      other.lang == lang;

  @override
  int get hashCode => Object.hash(file, label, lang);

  @override
  String toString() => 'DownloadSideFile($file, $label, $lang)';
}

/// What going on with a download, or trying it again, needs: the link's
/// address, its headers and whatever else whoever downloads keeps with it, as
/// a JSON object.
///
/// **It can hold cookies and tokens.** No text of this class shows any of it,
/// nor does a record that holds one, a row of the database or an error. Read
/// [data] where it is used, and never put it into a message or a log.
@immutable
final class DownloadLink {
  /// A link that holds [data], which must be JSON: strings, finite numbers,
  /// booleans, null, and lists and string-keyed maps of them. Anything else
  /// throws an [ArgumentError] that doesn't show it.
  factory DownloadLink(Map<String, Object?> data) {
    final String json;
    try {
      json = jsonEncode(data);
    } on Object {
      // Not the encoder's own error, which carries what it has encoded so far.
      throw ArgumentError('A link holds only what JSON can hold.');
    }
    return DownloadLink._(json);
  }

  const DownloadLink._(this.json);

  /// The link in [json], a row's text, or null when there is none or the text
  /// is damaged.
  @internal
  static DownloadLink? read(String? json) =>
      json == null || _objectIn(json) == null ? null : DownloadLink._(json);

  /// The text a row keeps. A getter and no `toJson` method: an encoder would
  /// call that one by itself.
  @internal
  final String json;

  /// What it holds, read anew at each call.
  Map<String, Object?> get data => _objectIn(json)!;

  /// Whether it is a task of v2's, which the import keeps under `v2`. The
  /// downloader that v2 used still has it, so it has to go there too.
  bool get holdsV2Task => data['v2'] != null;

  /// When the file was written that lay at the place of this task of v2's when
  /// it was imported, and isn't its film. Null when there was none, or it isn't
  /// v2's.
  int? get foreignUntilMs => switch (data) {
    {'v2': {'other': final int atMs}} => atMs,
    _ => null,
  };

  /// How large that file was.
  int? get foreignBytes => switch (data) {
    {'v2': {'otherSize': final int bytes}} => bytes,
    _ => null,
  };

  static Map<String, Object?>? _objectIn(String json) {
    try {
      final decoded = jsonDecode(json);
      return decoded is Map<String, Object?> ? decoded : null;
    } on FormatException {
      // Its text would show the link.
      return null;
    }
  }

  @override
  bool operator ==(Object other) => other is DownloadLink && other.json == json;

  @override
  int get hashCode => json.hashCode;

  /// Says that there is a link, and nothing of it.
  @override
  String toString() => 'DownloadLink(hidden)';
}

/// The text of [files] that a row keeps, or null when there are none.
@internal
String? sideFilesJson(List<DownloadSideFile> files) => files.isEmpty
    ? null
    : jsonEncode([
        for (final DownloadSideFile(:file, :label, :lang) in files)
          {
            'path': file.path,
            'root': ?file.root?.name,
            'label': label,
            'lang': ?lang,
          },
      ]);

/// The side files in [json], a row's text: none when there is none or it is
/// damaged, and of a list those that can be read.
@internal
List<DownloadSideFile> sideFilesOf(String? json) {
  if (json == null) return const [];
  final Object? decoded;
  try {
    decoded = jsonDecode(json);
  } on FormatException {
    return const [];
  }
  if (decoded is! List<Object?>) return const [];
  return [
    for (final entry in decoded)
      if (entry case {'path': final String path, 'label': final String label})
        if (fileOf(path, entry['root']) case final file?)
          DownloadSideFile(
            file: file,
            label: label,
            lang: switch (entry['lang']) {
              final String lang => lang,
              _ => null,
            },
          ),
  ];
}

/// The file a row holds as [path] and [root], or null when it holds none, or
/// a root this build doesn't know: its path alone would be some other place.
@internal
DownloadFile? fileOf(String? path, Object? root) {
  if (path == null) return null;
  if (root == null) return DownloadFile(path);
  final known = _roots[root];
  return known == null ? null : DownloadFile(path, root: known);
}

final Map<String, DownloadRoot> _roots = DownloadRoot.values.asNameMap();
