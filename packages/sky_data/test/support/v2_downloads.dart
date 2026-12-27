import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/src/import/v2_download_files.dart';
import 'package:sky_data/src/import/v2_download_join.dart';
import 'package:sky_data/src/models/download_models.dart';

/// Android's usual folder, v2's own in it.
const String kV2Folder = '/storage/emulated/0/Download';
const String kV2Films = '$kV2Folder/Skystream';

/// The file of the film [name] in v2's usual folder.
String v2FilmPath(String name, {String ending = 'mkv'}) =>
    '$kV2Films/$name/$name.$ending';

/// The name of a part of the package's.
String v2Part(Object number) => 'com.bbflight.background_downloader$number';

/// The folders of an Android install whose data lies in [data].
V2DownloadFolders androidFolders({
  String data = '/data/user/0/dev.spike.dl',
  List<String> downloads = const [kV2Folder],
  String system = 'android',
}) => V2DownloadFolders(
  support: '$data/files',
  preferences: '$data/shared_prefs/${p.posix.basename(data)}_preferences.xml',
  parts: ['$data/cache', '$data/files'],
  downloads: downloads,
  operatingSystem: system,
);

/// A task as the package's Dart side writes it: every key, and a full path
/// without its root. It is at its first try, unless it had more [tries] than
/// are left.
Map<String, Object?> v2Task(
  String id, {
  required String path,
  int started = 1000,
  int triesLeft = 0,
  int? tries,
  int parts = 1,
  int base = 4,
  Map<String, Object?> more = const {},
}) {
  final cut = path.lastIndexOf(RegExp(r'[/\\]'));
  final folder = cut < 0 ? '' : path.substring(0, cut);
  return {
    'url': 'https://films.example/$id',
    if (parts > 1) 'urls': ['https://films.example/$id'],
    if (parts > 1) 'chunks': parts,
    'filename': path.substring(cut + 1),
    'headers': {'Cookie': 'made-up=$id'},
    'httpRequestMethod': 'GET',
    'post': null,
    'retries': tries ?? triesLeft,
    'retriesRemaining': triesLeft,
    'creationTime': started,
    'updates': 3,
    'requiresWiFi': false,
    'allowPause': parts == 1,
    'priority': 5,
    'metaData': '',
    'displayName': 'made up',
    'taskId': id,
    'group': 'default',
    'baseDirectory': base,
    'directory': folder.startsWith('/') ? folder.substring(1) : folder,
    'taskType': parts > 1 ? 'ParallelDownloadTask' : 'DownloadTask',
    ...more,
  };
}

/// A record file's JSON: [task], and how it stands.
Map<String, Object?> v2Record(
  Map<String, Object?> task,
  V2TaskStatus status, {
  Map<String, Object?>? exception,
}) => {
  ...task,
  'status': status.index,
  'progress': 0.5,
  'expectedFileSize': -1,
  'exception': exception,
};

Map<String, Object?> v2Exception(
  String type, {
  int code = -1,
  String description = '',
}) => {'type': type, 'httpResponseCode': code, 'description': description};

/// A disk of which only the tests know: [files] by path, with their length and
/// time, and [folders] that can be listed though nothing is told of what lies
/// in them. Any other folder can be only when a file lies somewhere in it.
class FakeV2Disk implements V2Disk {
  FakeV2Disk({
    Map<String, (int length, int modifiedMs)> files = const {},
    this.folders = const {
      kV2Folder,
      '/data/user/0/dev.spike.dl/cache',
      '/data/user/0/dev.spike.dl/files',
    },
    this.ignoreCase = true,
    this.context,
  }) : files = {...files};

  final Map<String, (int length, int modifiedMs)> files;
  final Set<String> folders;
  final bool ignoreCase;
  final p.Context? context;

  /// The paths asked for, in order, folders and files.
  final List<String> asked = [];

  p.Context get _paths => context ?? p.posix;
  String _fold(String path) => ignoreCase ? path.toLowerCase() : path;

  @override
  V2File? file(String path) {
    asked.add(path);
    for (final MapEntry(:key, value: (length, modifiedMs)) in files.entries) {
      if (_fold(key) == _fold(path)) {
        return (length: length, modifiedMs: modifiedMs);
      }
    }
    return null;
  }

  @override
  List<String>? list(String folder) {
    asked.add(folder);
    final depth = _paths.split(folder).length;
    final names = {
      for (final path in files.keys)
        if (_paths.isWithin(_fold(folder), _fold(path)))
          _paths.split(path)[depth],
    };
    final isKnown = folders.any((it) => _fold(it) == _fold(folder));
    return names.isEmpty && !isKnown ? null : [...names];
  }
}

/// A file on the real disk, [length] bytes long without taking their room, and
/// last written at [modifiedMs].
File v2File(String path, {int length = 1000, int modifiedMs = 5000}) {
  final file = File(path)..createSync(recursive: true);
  file.openSync(mode: FileMode.write)
    ..truncateSync(length)
    ..closeSync();
  return file
    ..setLastModifiedSync(DateTime.fromMillisecondsSinceEpoch(modifiedMs));
}

/// What `download_metadata_box` holds of a download: its title, its [episode],
/// and nothing of how far it came. The box itself goes by the task's id.
Map<String, Object?> v2BoxRow(
  MultimediaItem item, {
  Episode? episode,
  int added = 1000,
}) => jsonDecode(
  jsonEncode({
    'item': item.toJson(),
    'episode': episode?.toJson(),
    'timestamp': added,
  }),
) as Map<String, Object?>;

/// The same of the film called [title].
Map<String, Object?> v2BoxFilm(String title, {int added = 1000}) => v2BoxRow(
  MultimediaItem(
    title: title,
    url: 'https://films.example/watch/$title',
    posterUrl: '',
    contentType: MultimediaContentType.movie,
  ),
  added: added,
);

/// A film as v2's box has it under the task [id], and the names in its path.
/// The same [film] is the same download.
V2DownloadTitle v2Film(
  String id, {
  String film = 'Sample Film',
  String? address,
  int added = 1000,
}) => (
  record: DownloadRecord.of(
    taskId: id,
    item: MultimediaItem(
      title: film,
      url: address ?? 'https://films.example/watch/$film',
      posterUrl: '',
      contentType: MultimediaContentType.movie,
    ),
    createdAtMs: added,
  ),
  names: (title: film, episode: null),
);

/// What the package's files say, without any file: [records] as the JSON of
/// record files, and [statuses], [progresses], [running] and [resumes] as that
/// of the preferences' four maps.
///
/// It goes through the reader's own parsing, from a preferences file and record
/// files that are written into a folder of the test's.
({Map<String, V2TaskRecord> records, int unreadable, V2Look look}) readV2(
  Directory scratch, {
  List<Map<String, Object?>> records = const [],
  Map<String, Map<String, Object?>> running = const {},
  Map<String, Map<String, Object?>> statuses = const {},
  Map<String, Map<String, Object?>> progresses = const {},
  Map<String, Map<String, Object?>> resumes = const {},
  List<Map<String, Object?>> resumeFiles = const [],
  V2Disk? disk,
  V2DownloadFolders Function(String data)? folders,
}) {
  final data = p.join(scratch.path, 'dev.spike.dl');
  final where = folders?.call(data) ?? androidFolders(data: data);
  writeV2Files(where, records: records, resumeFiles: resumeFiles);
  if (where.preferences case final path?) {
    File(path)
      ..createSync(recursive: true)
      ..writeAsStringSync(
        v2Preferences(
          running: running,
          statuses: statuses,
          progresses: progresses,
          resumes: resumes,
        ),
      );
  }
  return V2DownloadFiles(where, disk: disk ?? FakeV2Disk()).read();
}

/// Writes the package's files into the support folder of [folders].
void writeV2Files(
  V2DownloadFolders folders, {
  List<Map<String, Object?>> records = const [],
  List<Map<String, Object?>> resumeFiles = const [],
}) {
  void write(String folder, Object? id, Map<String, Object?> json) =>
      File(p.join(folders.support, folder, id == '' ? 'no id' : '$id'))
        ..createSync(recursive: true)
        ..writeAsStringSync(jsonEncode(json));
  for (final record in records) {
    write('backgroundDownloaderTaskRecords', record['taskId'], record);
  }
  for (final resume in resumeFiles) {
    final task = resume['task']! as Map<String, Object?>;
    write('backgroundDownloaderResumeData', task['taskId'], resume);
  }
}

/// Android's preferences with the package's four maps in them, as Android and
/// the package write them: `taskMap` holds objects, the others texts.
String v2Preferences({
  Map<String, Map<String, Object?>> running = const {},
  Map<String, Map<String, Object?>> statuses = const {},
  Map<String, Map<String, Object?>> progresses = const {},
  Map<String, Map<String, Object?>> resumes = const {},
}) {
  String escaped(Object? json) =>
      jsonEncode(json)
          .replaceAll('&', '&amp;')
          .replaceAll('"', '&quot;')
          .replaceAll('<', '&lt;')
          .replaceAll('>', '&gt;');
  String texts(Map<String, Map<String, Object?>> map) =>
      escaped({for (final e in map.entries) e.key: jsonEncode(e.value)});
  String line(String name, String text) =>
      '    <string name="com.bbflight.background_downloader.$name.v2">$text'
      '</string>\n';
  return "<?xml version='1.0' encoding='utf-8' standalone='yes' ?>\n<map>\n"
      '    <int name="made.up.number" value="60" />\n'
      '${line('taskMap', escaped(running))}'
      '${line('statusUpdateMap', texts(statuses))}'
      '${line('progressUpdateMap', texts(progresses))}'
      '${line('resumeDataMap', texts(resumes))}</map>\n';
}

/// An entry of the preferences' `statusUpdateMap`.
Map<String, Object?> v2StatusEntry(
  Map<String, Object?> task,
  V2TaskStatus status, {
  Map<String, Object?>? exception,
  int? code,
  Map<String, String>? headers,
}) => {
  'task': task,
  'taskStatus': status.index,
  'exception': exception,
  'responseBody': null,
  'responseStatusCode': code,
  'responseHeaders': headers,
  'mimeType': null,
  'charSet': null,
};

/// An entry of `resumeDataMap`, and what a ResumeData file holds.
Map<String, Object?> v2ResumeEntry(
  Map<String, Object?> task, {
  required String data,
  int start = 0,
  String? eTag,
}) => {'task': task, 'data': data, 'requiredStartByte': start, 'eTag': eTag};
