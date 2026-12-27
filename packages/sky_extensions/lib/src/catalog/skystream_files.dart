part of 'skystream_catalog.dart';

/// What names a plugin's staging folder: `.tmp-install-<pkg>-<ms>`, as v2
/// named it. The batch's old folders, `.tmp-install-old-<pkg>-<ms>`, share
/// it, so the first pass of a launch sweeps both.
const String _stagingPrefix = '.tmp-install-';

/// The name of v2's bytecode, which v2 compiled beside a plugin's script
/// (its `JsBasedProvider._qbcPath`): `<name>_v<digits>.qbc`, the name the
/// plugin's namespace with each character outside `[A-Za-z0-9_]` made `_`,
/// the digits its wrapper's version. The runtime's own cache never matches:
/// it names its files by 64 hex digits, `<key>.qbc` and `<key>.qbc.tmp`
/// (`JsBytecodeCache`), in `<support>/extensions/cache/js/`, outside the
/// plugin root.
final RegExp _v2Bytecode = RegExp(r'^[A-Za-z0-9_]+_v[0-9]+\.qbc$');

/// SkyStream's folder rules: the staging folders' names, the look at the
/// plugins' files, the sweep of a launch's first look (Rulings 2H-19, 2I-17 and
/// 2I-43), and a plugin's folder delete, found by Ruling 2H-37's containment.
/// The look, the sweep and the delete run with the catalog's lock held by
/// their callers, and none takes it; a staging folder is named outside it,
/// by a download.
extension _SkyStreamFiles on SkyStreamCatalog {
  /// A staging folder for [packageName], `.tmp-install-<pkg>-<ms>` under the
  /// plugin root, that no install under way has, recorded as under way by
  /// its path key ([catalogPathKey]).
  Directory _newStaging(String packageName) {
    final root = _pluginRoot().path;
    var ms = DateTime.now().millisecondsSinceEpoch;
    while (true) {
      final folder = Directory('$root/$_stagingPrefix$packageName-${ms++}');
      final key = catalogPathKey(folder.path);
      if (_staging.contains(key) || folder.existsSync()) continue;
      _staging.add(key);
      return folder;
    }
  }

  /// Ruling 2H-19's reconcile, under the lock, as plans 6C-4 and 6C-3 have it,
  /// at the start of each pass, [alone] in one that doesn't go over the whole
  /// system: each installed row whose folder, where Ruling 2H-37's containment
  /// puts it, is missing its files stays installed and gets an `install`
  /// failure row, in a write of its own. That row marks it
  /// (`ExtensionPluginRecord.filesMissing`): it runs nowhere, and each pass that
  /// updates fetches it again, until an install clears the row. One marked
  /// before keeps the row it has, which may tell why the last fetch failed, and
  /// one whose files are back loses it. Nothing else is written, and nothing is
  /// sent.
  ///
  /// **It says "gone" only of what it can tell**: nothing while the plugin root
  /// can't be read, or, [alone], isn't there ([mayTellGone]); and nothing of a
  /// plugin whose own folder can't be read. [alone], it passes over a plugin
  /// that a person is installing right now ([CatalogLedger.isInstalling]). The
  /// next look tells.
  ///
  /// It also ends what a swap left open that never ended: whose settings a
  /// plugin has now is said by its files ([_codeFrom],
  /// `ExtensionDataStore.settle`).
  ///
  /// The first look of a launch that can read the root then sweeps it
  /// ([_sweep]): its staging and old folders go, and so does v2's bytecode
  /// beside the installed plugins (Ruling 2I-17); its folders with no installed
  /// row are counted, and left until v3.1 retires the v2 import (Ruling 2I-43).
  Future<void> _reconcile({bool alone = false}) async {
    final root = _pluginRoot();
    final installed = [
      for (final row in await _plugins().list(SkyStreamCatalog._sky))
        if (row.installed) row,
    ];
    if (installed.isNotEmpty && !await mayTellGone(root, alone: alone)) return;
    final batch = CatalogBatch(SkyStreamCatalog._sky);
    var found = false;
    for (final row in installed) {
      if (alone && _ledger.isInstalling(row.id)) continue;
      final folder = resolvePluginPathWithin(root.path, row.id.id);
      if (folder == null) continue;
      final missing = await _filesAreMissing(Directory(folder));
      if (missing == null || missing == row.filesMissing) continue;
      found = true;
      if (missing) {
        batch.fail(
          ExtensionFailureWrite(
            id: row.id,
            kind: ExtensionFailureKinds.install,
            message: storedFilesMissing,
          ),
        );
      } else {
        batch.clear(row.id, kind: ExtensionFailureKinds.install);
      }
    }
    if (found) {
      await batch.commit(
        store: _writes(),
        repositories: _repositories(),
        plugins: _plugins(),
        at: _clock.now(),
      );
    }
    final open = await _data().unsettled();
    for (final row in installed) {
      if (!open.contains(row.id.id)) continue;
      await _data().settle(row.id, files: () => _codeFrom(row.id));
    }
    if (_swept) return;
    await _sweep(root, {for (final row in installed) row.id.id});
    _swept = true;
  }

  /// What the files in [plugin]'s folder say of their code: whether they are
  /// those its row is of, whose details are the text of its `meta.json`, or
  /// `plugin.json`, but for the address, which a pass that found the source has
  /// written there since ([_pinTo]); and the address the app wrote into
  /// `meta.json` as it was staged (Ruling 2H-2). Null while that can't be told:
  /// the folder has no code, or its text can't be read. A swap goes by it, so
  /// nothing is guessed.
  Future<({bool isOfRow, String? address})?> _codeFrom(
    ExtensionId plugin,
  ) async {
    try {
      final path = resolvePluginPathWithin(_pluginRoot().path, plugin.id);
      if (path == null || !await File('$path/plugin.js').exists()) return null;
      final meta = File('$path/meta.json');
      final hasMeta = await meta.exists();
      final said = await (hasMeta ? meta : File('$path/plugin.json'))
          .readAsString();
      final there = await withSkyStreamRepositoryUrl(said, null);
      if (there == null) return null;
      final details = await _plugins().details(plugin);
      return (
        isOfRow:
            details != null &&
            there == await withSkyStreamRepositoryUrl(details, null),
        // A `plugin.json` is the author's, who can write any address there.
        address: switch (hasMeta ? jsonDecode(said) : null) {
          {'repositoryUrl': final String address} => address,
          _ => null,
        },
      );
    } on Object {
      return null;
    }
  }

  /// Whether [folder] is missing the files a plugin needs: its `plugin.js`,
  /// or both its `meta.json` and its `plugin.json`. Null while the folder can't
  /// be read, so nobody can say.
  static Future<bool?> _filesAreMissing(Directory folder) async {
    final path = folder.path;
    final there =
        await File('$path/plugin.js').exists() &&
        (await File('$path/meta.json').exists() ||
            await File('$path/plugin.json').exists());
    if (there) return false;
    return await lookAtFolder(folder) == FolderLook.unreadable ? null : true;
  }

  /// Sweeps [root]:
  /// - **staging and old folders** (`.tmp-install-*`) are deleted, but those
  ///   of the installs under way, known by their folders' path keys
  ///   ([catalogPathKey]): `list` spells a folder apart from the catalog's
  ///   `'$root/…'`, with `\` on Windows (Ruling 2H-84);
  /// - **v2's bytecode** ([_v2Bytecode]) is deleted from the top of each
  ///   installed plugin's folder, and nothing else in it (Ruling 2I-17);
  /// - **its folders that no row of [installed] names are counted**, in one
  ///   log line, and left until v3.1 retires the v2 import (Ruling 2I-43):
  ///   v3's catalog writes the `meta.json` v2's installer did (Ruling 2H-2),
  ///   so v2's folders can't be told from v3's own, and the import's skip
  ///   keeps the old version's files on the device. A folder is matched by
  ///   its own name, the last segment `list` gives, by its folder key
  ///   ([_folderKey]): one case, Win32's trailing dots and spaces dropped.
  ///
  /// SkyStream stages folders, never a file of [kCatalogStagedMark]'s, so a
  /// name holding the mark is no leftover: it is a plugin's own, as
  /// `com.example.staged-hd` is, and is judged as any other (Ruling 2H-76).
  Future<void> _sweep(Directory root, Set<String> installed) async {
    final kept = {for (final name in installed) _folderKey(name)};
    var orphans = 0;
    try {
      if (!await root.exists()) return;
      await for (final entity in root.list(followLinks: false)) {
        final name = entity.uri.pathSegments.lastWhere((s) => s.isNotEmpty);
        if (entity is Directory && name.startsWith(_stagingPrefix)) {
          if (!_staging.contains(catalogPathKey(entity.path))) {
            await _deleteQuietly(entity);
          }
        } else if (entity is Directory &&
            !name.startsWith('.') &&
            !kept.contains(_folderKey(name))) {
          orphans++;
        }
      }
      for (final name in installed) {
        await _deleteV2Bytecode(root.path, name);
      }
    } on FileSystemException catch (error) {
      _warn(
        'SkyStream: the plugin folders could not be swept (${error.runtimeType})',
      );
    }
    if (orphans > 0) {
      _warn('SkyStream: $orphans plugin folders have no installed row');
    }
  }

  /// Deletes v2's bytecode from the folder of the installed plugin
  /// [packageName], where Ruling 2H-37's containment puts it: the files at
  /// its top that [_v2Bytecode] names, where v2 compiled them beside its
  /// script, and nothing else. A folder that is not there, or will not list,
  /// is left as it is.
  static Future<void> _deleteV2Bytecode(
    String rootPath,
    String packageName,
  ) async {
    final folder = resolvePluginPathWithin(rootPath, packageName);
    if (folder == null) return;
    final bytecode = <File>[];
    try {
      await for (final entity in Directory(folder).list(followLinks: false)) {
        if (entity is! File) continue;
        final name = entity.uri.pathSegments.lastWhere((s) => s.isNotEmpty);
        if (_v2Bytecode.hasMatch(name)) bytecode.add(entity);
      }
    } on FileSystemException {
      return;
    }
    for (final file in bytecode) {
      await _deleteQuietly(file);
    }
  }

  /// Deletes the folder of the plugin [packageName], where Ruling 2H-37's
  /// containment puts it ([resolvePluginPathWithin]), whatever its name
  /// looks like, quietly: a name that names no folder strictly inside the
  /// plugin root deletes nothing, and a folder that will not delete is left,
  /// counted by the next launch's reconcile.
  Future<void> _deleteFolder(String packageName) async {
    final folder = resolvePluginPathWithin(_pluginRoot().path, packageName);
    if (folder == null) return;
    await _deleteQuietly(Directory(folder));
  }
}

/// Deletes [entity] and what is in it, when it is there. A delete that fails
/// is left: an action's outcome never turns on cleaning up.
Future<void> _deleteQuietly(FileSystemEntity entity) async {
  try {
    if (await entity.exists()) await entity.delete(recursive: true);
  } on FileSystemException {
    // Left for the next launch's sweep.
  }
}
