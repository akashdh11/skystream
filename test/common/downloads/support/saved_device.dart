// What the tests of the saved copies share (plan 5A, Task 5A-3): a device whose
// downloads are real files in a folder of the test's own, with the store over a
// database in memory. Every title and address in these tests is made up.
import 'dart:convert' show HtmlEscape, jsonEncode;
import 'dart:io';
import 'dart:isolate' show Isolate;

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_data/sky_data.dart'
    show AppDatabase, DownloadFile, DownloadRecordStore, V2DownloadFolders;
import 'package:skystream/common/downloads/saved_files.dart';
import 'package:skystream/common/downloads/v2_arrivals.dart';

/// Make one inside a test, or in its `setUp`: it goes when the test ends.
class SavedDevice {
  /// The database is one in memory unless a test opens its own.
  SavedDevice({this._open = AppDatabase.memory}) {
    addTearDown(() {
      root.deleteSync(recursive: true);
      final noted = File(_noteOf(root.path));
      if (noted.existsSync()) noted.deleteSync();
    });
    // The person's own: a folder with nothing in it proves nothing on a desktop,
    // where these tests run.
    File(p.join(usual, 'notes.txt')).createSync(recursive: true);
  }

  final Directory root = Directory.systemTemp.createTempSync('saved_device_');

  /// Opened when a test first needs it.
  late final AppDatabase db = _opened();
  final AppDatabase Function() _open;
  late final DownloadRecordStore store = DownloadRecordStore(db);

  AppDatabase _opened() {
    final db = _open();
    addTearDown(db.close);
    return db;
  }

  /// The folder that v2 took without a choice.
  late final String usual = p.join(root.path, 'Download');

  /// A memory card. It is out until [insert].
  late final String card = p.join(root.path, 'card');

  /// The folder the person chose, or null.
  String? chosen;

  /// The app's Documents folder on an iPhone, which this device is while it has
  /// one.
  String? documents;

  /// How often somebody asked which folders there are.
  int foldersAsked = 0;

  late final LookedFiles files = LookedFiles(() {
    foldersAsked++;
    return folders();
  });

  Future<DownloadFolders> folders() async => switch (documents) {
    final own? => downloadFoldersOn(
      'ios',
      chosen: chosen,
      documents: () async => Directory(own),
    ),
    null => DownloadFolders(chosen: chosen, usual: usual),
  };

  /// What v2's downloader has left in the app's own folders, as on Android.
  late final V2DownloadFolders ofV2 = V2DownloadFolders(
    support: p.join(root.path, 'data', 'files'),
    preferences: p.join(root.path, 'data', 'shared_prefs', 'made_up.xml'),
    parts: [
      for (final name in ['cache', 'files'])
        (Directory(
          p.join(root.path, 'data', name),
        )..createSync(recursive: true)).path,
    ],
    moved: p.join(root.path, 'data', 'no_backup', 'v2_parts'),
    downloads: [usual],
    operatingSystem: 'android',
  );

  /// Lets v2's downloader say that it has finished the tasks of [taskIds], as
  /// it does while the app is gone.
  void sayFinished(List<String> taskIds) => File(ofV2.preferences!)
    ..createSync(recursive: true)
    ..writeAsStringSync(
      '<map>\n<string name="com.bbflight.background_downloader.'
      'statusUpdateMap.v2">'
      '${const HtmlEscape().convert(jsonEncode({
        for (final id in taskIds) id: {'taskStatus': 2},
      }))}'
      '</string>\n</map>\n',
    );

  /// The look at v2's unfinished ones, which counts its [V2Looks.runs].
  late final V2Looks arrivals = V2Looks(ofV2);

  void insert() => Directory(card).createSync();

  /// The folders that somebody has listed, each time.
  List<String> get listed {
    final noted = File(_noteOf(root.path));
    return noted.existsSync() ? noted.readAsLinesSync() : const [];
  }

  /// The file at [path] below [folder], [usual] unless given, whether it is
  /// there or not.
  DownloadFile at(String path, {String? folder}) =>
      DownloadFile(p.joinAll([folder ?? usual, ...p.posix.split(path)]));

  /// Makes that file, of [bytes], last written to at [time].
  DownloadFile put(
    String path, {
    String? folder,
    int bytes = 3,
    DateTime? time,
  }) {
    final file = File(at(path, folder: folder).path);
    file.parent.createSync(recursive: true);
    file.writeAsBytesSync(List.filled(bytes, 0));
    if (time != null) file.setLastModifiedSync(time);
    return DownloadFile(file.path);
  }

  /// Makes a row as one from before schema 4 is, which had no id: [save] it
  /// without a phase first.
  Future<void> age(String taskId) => db.customStatement(
    'UPDATE download_records SET title_key = NULL, episode_key = NULL '
    'WHERE task_id = ?',
    [taskId],
  );
}

/// The look at v2's unfinished downloads, on the real disk and on an isolate of
/// its own, which counts how often that is started.
class V2Looks {
  V2Looks(this._folders);

  final V2DownloadFolders _folders;

  int foldersAsked = 0;
  int runs = 0;

  /// Runs once the disk has answered, before the look gives its answer.
  Future<void> Function()? meanwhile;

  late final V2Arrivals look = V2Arrivals(
    folders: () async {
      foldersAsked++;
      return _folders;
    },
    runInWorker: <R>(computation) async {
      runs++;
      final answer = await Isolate.run(computation);
      await meanwhile?.call();
      return answer;
    },
  );
}

/// Lists the folder at [path] as the app does, and writes that down beside the
/// device ([SavedDevice.listed]): it runs on an isolate of its own.
Future<bool> _listedAndNoted(String path) {
  final parts = p.split(path);
  final at = parts.indexWhere((part) => part.startsWith('saved_device_'));
  File(_noteOf(p.joinAll(parts.take(at + 1))))
      .writeAsStringSync('$path\n', mode: FileMode.append);
  return folderCanTell(path);
}

/// Not on the device: a look changes nothing there, and tests say so.
String _noteOf(String root) => '$root.listed';

/// The look at the real disk, which counts what it is asked, and lets a test do
/// something while it is there.
class LookedFiles extends SavedFiles {
  LookedFiles(Future<DownloadFolders> Function() folders)
    : super(folders: folders, canTell: _listedAndNoted);

  /// The files of each look that had any, in order.
  final looked = <List<DownloadFile>>[];

  /// Runs once the disk has answered, before the look gives its answer.
  Future<void> Function()? meanwhile;

  /// How long the last look was to take at most, or null for as long as the
  /// disk goes on answering.
  Duration? within;

  @override
  Future<Map<DownloadFile, FileLook>> look(
    Iterable<DownloadFile> files, {
    Duration? within,
    bool saysGone = true,
  }) async {
    final asked = files.toList();
    this.within = within;
    if (asked.isNotEmpty) looked.add(asked);
    final answer = await super.look(asked, within: within, saysGone: saysGone);
    await meanwhile?.call();
    return answer;
  }
}
