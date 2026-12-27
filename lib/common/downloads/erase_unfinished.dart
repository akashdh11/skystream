/// Erases all unfinished downloads, for Factory Reset (plan 5B, R23).
library;

import 'dart:async' show TimeoutException;
import 'dart:io';
import 'dart:isolate' show Isolate;

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart' show MissingPluginException;
import 'package:path/path.dart' as p;
import 'package:sky_data/sky_data.dart'
    show PrefKeys, Preferences, V2DownloadFiles, V2DownloadFolders;
import 'package:sky_downloads/sky_downloads.dart'
    show
        DiskException,
        EngineDisk,
        EngineFolder,
        FileMissing,
        FolderHold,
        KnownDownload,
        LeftParts,
        Part,
        RealDisk,
        WatchedDisk,
        partPath,
        partPlaceOf,
        partsFolder,
        sweepParts;
import 'package:skystream/common/data/v2_download_folders.dart';
import 'package:skystream/common/downloads/download_folder.dart'
    show filmFolders;
import 'package:skystream/common/downloads/downloads_at_work.dart';
import 'package:skystream/common/downloads/engine_home.dart'
    show appNameIn, engineFolderIn;
import 'package:skystream/common/downloads/headless/engine_channel.dart'
    show AppChannel;
import 'package:skystream/common/downloads/ios_downloads.dart'
    show streamFolderIn;
import 'package:skystream/common/downloads/package_downloader.dart'
    show endAllOnIos;
import 'package:skystream/common/downloads/saved_files.dart';
import 'package:skystream/common/downloads/v2_parts.dart';
import 'package:skystream/common/downloads/v2_tasks.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;

/// Stops whatever downloads, and deletes every film that isn't finished: the
/// parts, what the engine has written down of them, and what v2's downloader
/// has left. Finished films stay, with their subtitles.
///
/// Nothing starts again in this run of the app. Answers true when all of it is
/// gone, and false when something wouldn't go: then it may be called again. It
/// never throws.
///
/// Call it before anything else is erased. It goes by the app's [support] folder
/// and by [prefs], which know the folders, and needs no database: that may be
/// what is broken. Without [prefs], when the settings can't be read, each
/// download still says itself where its part is.
///
/// A part on a card that is out, or one whose place nobody knows any more, makes
/// it false, and what is known of it stays: it can lie there hidden with
/// gigabytes. So a next try finds the one on the card once that is back. The
/// other one goes past a person's "delete the rest".
///
/// On Android the engine runs without the app, so Kotlin ends it first (plan 5C,
/// R11). When it won't go, nothing is deleted: a loader that still closes its
/// files would put them back, with links and cookies in them.
Future<bool> eraseUnfinishedDownloads({
  required Directory support,
  required Preferences? prefs,
  @visibleForTesting DownloadsAtWork? atWork,
  @visibleForTesting EngineDisk disk = const RealDisk(),
  @visibleForTesting V2Tasks? tasks,
  @visibleForTesting Future<DownloadFolders> Function()? folders,
  @visibleForTesting Future<V2DownloadFolders> Function()? foldersOfV2,
  @visibleForTesting String? system,
  @visibleForTesting Future<bool> Function() endAll = endAllOnIos,
  // Longer than Kotlin takes at the most (`AppChannel.stopAll`).
  @visibleForTesting Duration endsWithin = const Duration(seconds: 16),
}) async {
  final os = system ?? Platform.operatingSystem;
  final patient = WatchedDisk(disk, within: const Duration(seconds: 5));
  // Kotlin is asked first, and the app lets go of the engine meanwhile.
  final hasEnded = os == 'android' ? _endEngine(endsWithin) : null;
  await (atWork ?? DownloadsAtWork.app).stopAll();
  if (!(await hasEnded ?? true)) return false;
  var isAllGone = true;
  for (final step in <Future<bool> Function()>[
    if (os == 'ios') () => _eraseOnIos(tasks, support, endAll),
    () => _eraseOurs(
      patient,
      support,
      os,
      folders ??
          () => downloadFoldersOn(
            os,
            chosen: prefs?.peek(PrefKeys.downloadDirectory),
          ),
    ),
    // On iOS the package itself still downloads, and erases its own.
    if (os != 'ios')
      () async => _eraseV2(
        patient,
        tasks ?? V2Tasks(importIsDone: () => true, support: () => support),
        await (foldersOfV2 ??
            () => v2DownloadFolders(support: support, prefs: prefs))(),
        v2PartsFolder(support, operatingSystem: os),
      ),
  ]) {
    try {
      if (!await step()) isAllGone = false;
    } on Object catch (error) {
      // Its type alone: the text could hold a path or a title.
      talker.warning('Downloads: not all was erased (${error.runtimeType})');
      isAllGone = false;
    }
  }
  if (os == 'android' && isAllGone) {
    // An engine that gave no answer can have written something meanwhile.
    final own = engineFolderIn(support, operatingSystem: os);
    if (await _isThere(patient, own)) return false;
  }
  return isAllGone;
}

/// Ends Android's engine without a screen, and answers whether whoever deletes
/// may begin. It has gone, or there is none, or nobody has said anything for the
/// time that one may take at the most.
Future<bool> _endEngine(Duration within) async {
  try {
    final hasGone = await AppChannel.app.stopAll().timeout(within);
    if (!hasGone) talker.warning('Downloads: the engine would not end');
    return hasGone;
  } on MissingPluginException {
    return true;
  } on TimeoutException {
    talker.warning('Downloads: nobody has said that the engine has ended');
    return true;
  } on Object catch (error) {
    talker.warning(
      'Downloads: the engine was not ended (${error.runtimeType})',
    );
    return false;
  }
}

Future<bool> _isThere(EngineDisk disk, String folder) async {
  try {
    return await disk.hasFolder(folder);
  } on DiskException {
    return true;
  }
}

/// On iOS the system has them all, ours and v2's. They end before their parts
/// are looked for: one that comes to its end meanwhile puts its film there.
///
/// What the package has written down goes last, and stays when a task wouldn't
/// end: the next try has to find it.
Future<bool> _eraseOnIos(
  V2Tasks? tasks,
  Directory support,
  Future<bool> Function() endAll,
) async =>
    await endAll() &&
    await (tasks ?? V2Tasks(importIsDone: () => true, support: () => support))
        .eraseAll();

/// Our own engine's. On iOS it has the streams, and the films' recipes stand in
/// the same form in the folder of the system's.
Future<bool> _eraseOurs(
  EngineDisk disk,
  Directory support,
  String os,
  Future<DownloadFolders> Function() ask,
) async {
  final folder = EngineFolder(
    disk,
    engineFolderIn(support, operatingSystem: os),
  );
  final streams = EngineFolder(disk, streamFolderIn(support));
  final hasStreams = os == 'ios' && await disk.hasFolder(streams.path);
  if (!await disk.hasFolder(folder.path)) return true;
  // Another copy of the app downloads.
  if (await folder.take() != FolderHold.ours) return false;
  var isAllGone = true;
  try {
    if (hasStreams && await streams.take() != FolderHold.ours) return false;
    final installation = await folder.installation(
      appNameIn(support, operatingSystem: os),
    );
    final films = await filmFolders(await ask(), isAndroid: os == 'android');
    // Where parts lie by what is written down, whatever the settings say today.
    final written = <String>{};
    final unplaced = <(EngineFolder, String)>[];
    for (final engine in [folder, if (hasStreams) streams]) {
      written.addAll((await engine.away()).values);
      for (final known in await engine.all()) {
        if (known.part case final part?) {
          if (partPlaceOf(part) case final place?) written.add(place.folder);
        } else if (os != 'ios' && !_hasNoPart(known)) {
          // On iOS there is one folder only.
          unplaced.add((engine, known.id));
          continue;
        }
        try {
          await Part.remove(engine, known.id);
        } on DiskException {
          // Also one that may be a film by now, on a card that is out.
          isAllGone = false;
        }
      }
    }
    final places = {...films.keys, ...written};
    // One whose recipe can't be read lies somewhere all the same. If it is in
    // none of these folders, only the person can still find it.
    for (final (engine, id) in unplaced) {
      if (await _isIn(places, id, disk, installation)) {
        await engine.forget(id);
      } else {
        isAllGone = false;
      }
    }
    for (final place in places) {
      await sweepParts(
        disk,
        folder: place,
        installation: installation,
        ids: const {},
        isOurs: films[place] ?? false,
      );
      if (!await _isEmptied(disk, place, installation)) isAllGone = false;
    }
    for (final place in written) {
      if (await _isOut(disk, place, os)) isAllGone = false;
    }
  } finally {
    await streams.letGo();
    await folder.letGo();
  }
  // As long as a part is left, the folder says where it is.
  if (isAllGone) {
    if (hasStreams) await Directory(streams.path).delete(recursive: true);
    await Directory(folder.path).delete(recursive: true);
  }
  return isAllGone;
}

/// Whether nothing was loaded of a download yet, and there is no part: its
/// recipe is always written first.
bool _hasNoPart(KnownDownload known) =>
    known.recipe is FileMissing && known.journal is FileMissing;

/// Whether the part of [id] lies in one of these [places].
Future<bool> _isIn(
  Set<String> places,
  String id,
  EngineDisk disk,
  String installation,
) async {
  for (final place in places) {
    final part = partPath((folder: place, installation: installation, id: id));
    if (await disk.length(part) != null) return true;
  }
  return false;
}

/// Whether the drive with [films] on it isn't there, the folder that films go
/// to. Somebody can also have deleted that one, and its parts with it: then the
/// folder is still there that it was made in. On a computer that can also be the
/// place where a drive goes, which is empty while the drive is out.
Future<bool> _isOut(EngineDisk disk, String films, String os) async {
  if (await disk.hasFolder(films)) return false;
  final above = p.dirname(films);
  if (!await disk.hasFolder(above)) return true;
  return os != 'android' && os != 'ios' && (await disk.list(above)).isEmpty;
}

/// Whether no part of this [installation] is left in [place]. The hidden folders
/// go with the last one.
Future<bool> _isEmptied(
  EngineDisk disk,
  String place,
  String installation,
) async {
  final all = partsFolder(place);
  final own = p.join(all, installation);
  if (await disk.hasFolder(own)) {
    if ((await disk.list(own)).isNotEmpty) return false;
    await disk.deleteFolder(own);
  }
  if (await disk.hasFolder(all) && (await disk.list(all)).isEmpty) {
    await disk.deleteFolder(all);
  }
  return true;
}

/// What v2's downloader has left: its jobs, its parts and all it has written
/// down.
Future<bool> _eraseV2(
  EngineDisk disk,
  V2Tasks tasks,
  V2DownloadFolders folders,
  String moved,
) async {
  final os = folders.operatingSystem;
  if (os == 'android') {
    var isAllGone = await tasks.eraseAll();
    final staying = await V2Parts(
      folder: moved,
      atWork: DownloadsAtWork(),
    ).gather(v2PartFolders(folders));
    if (staying.isNotEmpty) isAllGone = false;
    return await _eraseTaken(disk, moved, os) && isAllGone;
  }
  final areTakenGone = await _eraseTaken(disk, moved, os);
  // Here only what it has written down says which files of the temporary folder
  // are its own. So that goes last, and stays when a part wouldn't go: the next
  // try has to find it.
  final areGone = await Isolate.run(() => _deletePartsNamedIn(folders));
  return areGone && await tasks.eraseAll() && areTakenGone;
}

/// Deletes the parts of the downloads that were taken over from v2, and then the
/// folder [moved] with what is written down of them: only that knows of one that
/// isn't at our engine yet, and of one that was brought to a folder where films
/// no longer go. So it stays when one of them wouldn't go, or is out.
Future<bool> _eraseTaken(EngineDisk disk, String moved, String os) async {
  final parts = LeftParts(disk, moved);
  var areGone = true;
  for (final id in await parts.ids()) {
    try {
      final brought = switch ((await parts.of(id))?.to) {
        final to? => partPlaceOf(to)?.folder,
        null => null,
      };
      if (brought != null && await _isOut(disk, brought, os)) {
        areGone = false;
        continue;
      }
      await parts.drop(id, evenThere: true);
    } on DiskException {
      areGone = false;
    }
  }
  if (!areGone) return false;
  final folder = Directory(moved);
  if (await folder.exists()) await folder.delete(recursive: true);
  return true;
}

/// Deletes the parts that v2's downloader has written down, and answers whether
/// none is left. One that won't go keeps no other back.
bool _deletePartsNamedIn(V2DownloadFolders folders) {
  var areGone = true;
  for (final resume in V2DownloadFiles(folders).look().resumes.values) {
    if (resume.part case final part?) {
      try {
        final file = File(part);
        if (file.existsSync()) file.deleteSync();
      } on FileSystemException {
        areGone = false;
      }
    }
  }
  return areGone;
}
