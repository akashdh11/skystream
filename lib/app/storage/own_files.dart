import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart'
    show
        getApplicationCacheDirectory,
        getLibraryDirectory,
        getTemporaryDirectory;
import 'package:sky_data/sky_data.dart' show OneFileSecureStore;
import 'package:skystream/app/shell/desktop_platform.dart'
    show isDesktopPlatform;
import 'package:skystream/app/storage/data_fates.dart'
    show AppFolder, Fate, storedFiles;

/// What [OwnFiles.delete] couldn't delete, as far as it matters.
///
/// - `vital`: something the app must not run with after a reset is there: the
///   library or the settings;
/// - `v2Boxes`: a file is there that v2's library would be imported from again;
/// - `names`: what is there, for the log.
typedef LeftFiles = ({bool vital, bool v2Boxes, String names});

/// Every file of the app's on this device, for a Factory Reset, which deletes
/// them by hand on every system but Android (plan 6F, R12 and §3).
///
/// **The support folder and the cache folder are the app's own,** so all of what
/// is in them goes, whether [storedFiles] names it or not, but for what stays
/// [Fate.always]: how a second start finds the first one, and the reset's note.
/// Finished downloads and what a person saved lie elsewhere.
///
/// **On Linux and Windows the temporary folder is everybody's,** and the folder
/// of the pictures in it is shared with every app that uses the same library. Of
/// that go the pictures that our records name.
final class OwnFiles {
  /// The files in [support] and [cache], the pictures in [sharedTemp], and
  /// [elsewhere], files and folders by their paths.
  const OwnFiles({
    required this.support,
    this.cache,
    this.sharedTemp,
    this.elsewhere = const [],
  });

  /// Where they are on [platform], for an app whose support folder is
  /// [support].
  ///
  /// On a desktop both folders lie among those of other apps, and a build
  /// without an id would be given the folder that holds them all. So one that
  /// doesn't bear the app's name isn't touched, and it fails when that is the
  /// support folder.
  static Future<OwnFiles> ofThisDevice(
    Directory support,
    TargetPlatform platform,
  ) async {
    final isDesktop = isDesktopPlatform(platform);
    if (isDesktop && !_bearsOurName(support.path)) {
      throw StateError("the support folder isn't the app's own");
    }
    var cache = await _pathOf(getApplicationCacheDirectory);
    if (isDesktop && cache != null && !_bearsOurName(cache)) cache = null;
    switch (platform) {
      case TargetPlatform.iOS || TargetPlatform.macOS:
        final library = await _pathOf(getLibraryDirectory);
        return OwnFiles(
          support: support.path,
          cache: cache,
          elsewhere: [
            if (library != null)
              ...applePages(
                library: library,
                id: p.basename(support.path),
                isOwn: platform == TargetPlatform.iOS,
              ),
          ],
        );
      case TargetPlatform.windows:
        return OwnFiles(
          support: support.path,
          cache: cache,
          sharedTemp: await _pathOf(getTemporaryDirectory),
          elsewhere: [if (cache != null) windowsPages(cache)],
        );
      default:
        return OwnFiles(
          support: support.path,
          cache: cache,
          sharedTemp: await _pathOf(getTemporaryDirectory),
        );
    }
  }

  /// Whether the app's name is in that of the folder at [path], as it is in every
  /// id, product and program of ours.
  static bool _bearsOurName(String path) =>
      p.basename(path).toLowerCase().contains('skystream');

  /// The path of a folder that [ask] has the system name, or null when it can't:
  /// the app then runs without it, and a reset must get through as well.
  static Future<String?> _pathOf(Future<Directory> Function() ask) async {
    try {
      return (await ask()).path;
    } on Object {
      return null;
    }
  }

  /// Where the web views of iOS and macOS keep cookies and sites' data, in the
  /// [library] folder. It is [isOwn] on iOS. On a Mac, where no build of ours
  /// has a sandbox, it is the person's, and only what bears the app's [id] is
  /// ours.
  static List<String> applePages({
    required String library,
    required String id,
    required bool isOwn,
  }) => [
    for (final folder in const ['WebKit', 'Cookies', 'HTTPStorages'])
      if (isOwn)
        p.join(library, folder)
      else ...[
        p.join(library, folder, id),
        p.join(library, folder, '$id.binarycookies'),
      ],
  ];

  /// Where the Windows web view keeps them: beside the app's folder [cache],
  /// `…\<company>\<product>`, in `…\<product>\WebView2`
  /// (`challenge_browser_plugin.cpp`).
  static String windowsPages(String cache) =>
      p.join(p.dirname(p.dirname(cache)), p.basename(cache), 'WebView2');

  final String support;
  final String? cache;
  final String? sharedTemp;
  final List<String> elsewhere;

  /// Deletes them, off this isolate, and says what is left. What is held by
  /// somebody is tried again until [patience] is over. It never fails.
  Future<LeftFiles> delete({Duration patience = Duration.zero}) =>
      _onAWorker(this, patience);
}

/// A function of its own, so that the worker's closure takes nothing along but
/// these two.
Future<LeftFiles> _onAWorker(OwnFiles files, Duration patience) =>
    Isolate.run(() => deleteFiles(files, patience: patience));

/// [OwnFiles.delete], on this isolate.
Future<LeftFiles> deleteFiles(
  OwnFiles files, {
  Duration patience = Duration.zero,
  Duration pause = const Duration(milliseconds: 250),
}) async {
  final since = Stopwatch()..start();
  // While their records are there.
  final pictures = await _ourPictures(files);
  while (true) {
    final left = <String>[
      for (final path in [...pictures, ...files.elsewhere])
        if (!await _isGone(path)) path,
      ...await _emptied(files.support, except: _staying),
      if (files.cache case final cache? when !p.equals(files.support, cache))
        ...await _emptied(cache),
    ];
    if (left.isEmpty || since.elapsed >= patience) {
      final names = [
        for (final path in left)
          if (p.equals(p.dirname(path), files.support)) p.basename(path),
      ];
      return (
        // A folder that can't be looked into may hold anything.
        vital: left.contains(files.support) || names.any(_isVital),
        v2Boxes: names.any(isV2Box),
        names: left.map(p.basename).join(', '),
      );
    }
    await Future<void>.delayed(pause);
  }
}

/// What stays in the support folder: nothing of the person's is in it.
final Set<String> _staying = {
  for (final (:folder, :name, :fate) in storedFiles)
    if (folder == AppFolder.support && fate == Fate.always) name,
};

/// The library, with its log and its index, that of each profile, both files of settings on Linux and
/// Windows, and the copy of the secure store that a change on Windows was cut off
/// with: with the store's own file gone, the next start would put it back.
bool _isVital(String name) =>
    name.startsWith('skystream.db') ||
    _ofAProfile.hasMatch(name) ||
    name.startsWith('skystream_preferences.json') ||
    name == 'shared_preferences.json' ||
    name == OneFileSecureStore.windowsFileName + OneFileSecureStore.keptEnding;

final RegExp _ofAProfile = RegExp(r'^skystream-[0-9a-f]{32}\.db');

/// Whether [name] is that of a box of v2's, by which the import finds that v2 was
/// here: also of a copy that v2 was writing, or of a box it had moved aside.
bool isV2Box(String name) => name.contains('.hive');

/// The pictures of ours in a temporary folder that isn't ours alone, by the
/// records the library keeps of them in the support folder.
Future<List<String>> _ourPictures(OwnFiles files) async {
  final temp = files.sharedTemp;
  if (temp == null) return const [];
  try {
    final records = jsonDecode(
      await File(p.join(files.support, 'libCachedImageData.json'))
          .readAsString(),
    );
    final folder = p.join(temp, 'libCachedImageData');
    return [
      if (records is List)
        for (final record in records)
          if (record case {'relativePath': final String name})
            // Never the folder itself, nor a way out of it.
            if (p.join(folder, name) case final path
                when p.isWithin(folder, path))
              path,
    ];
  } on Object {
    // No records, or none that can be read: they are nobody's that we know of.
    return const [];
  }
}

/// Deletes all of what is in [folder] but [except], and answers with what is
/// still there: with the folder itself when it can't be looked into.
Future<List<String>> _emptied(
  String folder, {
  Set<String> except = const {},
}) async {
  final List<FileSystemEntity> held;
  try {
    held = await Directory(folder).list(followLinks: false).toList();
  } on FileSystemException {
    return [if (await Directory(folder).exists()) folder];
  }
  return [
    for (final FileSystemEntity(:path) in held)
      if (!except.contains(p.basename(path)))
        if (!await _isGone(path)) path,
  ];
}

/// Deletes the file, the folder or the link at [path], and says whether nothing
/// is there any more. Of a folder that can't go as a whole, what can go goes: a
/// single file that is held would otherwise keep all the others.
Future<bool> _isGone(String path) async {
  final type = await FileSystemEntity.type(path, followLinks: false);
  if (type == FileSystemEntityType.notFound) return true;
  try {
    await (type == FileSystemEntityType.directory
            ? Directory(path)
            : type == FileSystemEntityType.link
            ? Link(path)
            : File(path))
        .delete(recursive: true);
    return true;
  } on FileSystemException {
    if (type == FileSystemEntityType.directory) await _emptied(path);
    return false;
  }
}
