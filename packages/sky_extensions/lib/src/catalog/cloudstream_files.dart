part of 'cloudstream_catalog.dart';

/// CloudStream's file rules: the sweep of `plugins/` at a launch's first
/// look and the names it judges files by (Rulings 2H-15 and 2H-55 M1), the
/// files the installed rows name and the runtime holds, and the deletes
/// made under Ruling 2H-55's guards. Each runs with the catalog's lock
/// held by its caller, and none takes it.
extension _CloudStreamFiles on CloudStreamCatalog {
  /// Ruling 2H-15's sweep, under the lock, over `plugins/` under [root]. Each
  /// file is judged in this order, its name compared ignoring case, on every
  /// platform, as a case-insensitive volume reads it (Ruling 2H-55):
  /// 1. **an installed row's current file** is kept, first of all;
  /// 2. **a staged file**, by [CatalogBatch.stagedFileFor]'s exact shape
  ///    ([_isStagedName]), a download a crash left, is deleted, but those of
  ///    the installs under way;
  /// 3. **a file of an installed row whose details don't read**, by its
  ///    name, is kept: its current file is not known, and a row of another
  ///    case of its name must not take it (Ruling 2H-63);
  /// 4. **a plugin's own file**, `<name>.cs3` (v2's path) or
  ///    `<name>@<digits>.cs3` in its repository's folder, is deleted. A
  ///    plugin is a row installed whose details read, so its current file is
  ///    known, or a row uninstalled from a repository it names, whose file
  ///    no release came for (a plugin switched off is never registered, so
  ///    never let go of);
  /// 5. **any other file**, which no row names, is kept and counted, in one
  ///    log line: v2's device suites install into the same folders.
  Future<void> _sweep() async {
    final root = _root().path;
    final installed = await _plugins().installedWithDetails(
      CloudStreamCatalog._cs,
    );
    final sources = await _sourcesOf(installed);
    final current = {
      for (final source in sources.values)
        _fold(catalogPathKey(source.filePath)),
    };
    final owned = <String>{};
    final unreadable = <String>{};
    for (final row in await _plugins().list(CloudStreamCatalog._cs)) {
      final (slug, internalName) = CloudStreamCatalog._partsOf(row.id);
      if (slug == null) continue;
      final key = _fold('$slug/${cloudStreamFileName(internalName)}');
      if (row.installed && !sources.containsKey(row.id)) {
        unreadable.add(key);
      } else if (row.installed || row.repositoryUrl != null) {
        owned.add(key);
      }
    }
    var orphans = 0;
    final plugins = Directory('$root/plugins');
    try {
      if (!await plugins.exists()) return;
      await for (final folder in plugins.list(followLinks: false)) {
        if (folder is! Directory) {
          if (current.contains(_fold(catalogPathKey(folder.path)))) continue;
          if (await _sweptStaged(folder)) continue;
          orphans++;
          continue;
        }
        final slug = _nameOf(folder);
        await for (final entity in folder.list(followLinks: false)) {
          if (current.contains(_fold(catalogPathKey(entity.path)))) continue;
          if (await _sweptStaged(entity)) continue;
          final owner = entity is File ? _ownerOf(_nameOf(entity)) : null;
          final key = owner == null ? null : _fold('$slug/$owner');
          if (unreadable.contains(key)) continue;
          if (owned.contains(key)) {
            await _deleteQuietly(entity);
          } else {
            orphans++;
          }
        }
      }
    } on FileSystemException catch (error) {
      _warn(
        'CloudStream: the plugin files could not be swept '
        '(${error.runtimeType})',
      );
    }
    if (orphans > 0) {
      _warn('CloudStream: $orphans plugin files have no installed row');
    }
  }

  /// Whether [entity] is a staged file ([_isStagedName]) a crash left,
  /// deleted now; one of an install under way is left, and counts as swept.
  Future<bool> _sweptStaged(FileSystemEntity entity) async {
    if (entity is! File || !_isStagedName(_nameOf(entity))) return false;
    if (!_staging.contains(catalogPathKey(entity.path))) {
      await _deleteQuietly(entity);
    }
    return true;
  }

  /// Whether [name] has [CatalogBatch.stagedFileFor]'s exact shape for a
  /// plugin's file: a leading `.`, a `….cs3` name, then [kCatalogStagedMark]
  /// and a nonce of `[0-9a-z]` (Ruling 2H-55 M1). So a plugin whose own name
  /// holds the mark (`Foo.staged-x@3.cs3`) is never taken for one.
  static bool _isStagedName(String name) {
    if (!name.startsWith('.')) return false;
    final mark = name.lastIndexOf(kCatalogStagedMark);
    if (mark < 1) return false;
    final target = name.substring(1, mark);
    final nonce = name.substring(mark + kCatalogStagedMark.length);
    if (target.length <= '.cs3'.length || !target.endsWith('.cs3')) {
      return false;
    }
    if (nonce.isEmpty) return false;
    for (var i = 0; i < nonce.length; i++) {
      final unit = nonce.codeUnitAt(i);
      final digit = unit >= 0x30 && unit <= 0x39;
      final letter = unit >= 0x61 && unit <= 0x7A;
      if (!digit && !letter) return false;
    }
    return true;
  }

  /// The plugin whose own file [name] is, by its file's name, v2's
  /// `<name>.cs3` or `<name>@<digits>.cs3`; or null.
  static String? _ownerOf(String name) {
    const suffix = '.cs3';
    if (!name.endsWith(suffix)) return null;
    final base = name.substring(0, name.length - suffix.length);
    final at = base.lastIndexOf('@');
    if (at < 0) return base;
    final version = base.substring(at + 1);
    if (version.isEmpty) return null;
    for (var i = 0; i < version.length; i++) {
      final unit = version.codeUnitAt(i);
      if (unit < 0x30 || unit > 0x39) return null;
    }
    return base.substring(0, at);
  }

  /// The files the installed CloudStream rows name, each resolved as
  /// `CloudStreamPluginSource.readAll` resolves it, off the UI isolate,
  /// normalised ([catalogPathKey]) and folded to one case ([_fold]).
  Future<Set<String>> _currentFiles() async => {
    for (final source in (await _sourcesOf(
      await _plugins().installedWithDetails(CloudStreamCatalog._cs),
    )).values)
      _fold(catalogPathKey(source.filePath)),
  };

  /// The files of [installed]'s switched-off plugins, each resolved as
  /// `CloudStreamPluginSource.readAll` resolves it, by id: those the runtime
  /// never holds, so no release comes for them.
  Future<Map<ExtensionId, String>> _switchedOffFiles(
    List<(ExtensionPluginRecord, String?)> installed,
  ) async {
    final off = [
      for (final (row, details) in installed)
        if (row.installed && !row.enabled) (row, details),
    ];
    if (off.isEmpty) return const {};
    return {
      for (final MapEntry(key: id, value: source) in (await _sourcesOf(
        off,
      )).entries)
        id: source.filePath,
    };
  }

  /// Deletes [path], the file of [plugin], uninstalled or updated now, under
  /// Ruling 2H-55's four guards: it lies under the CloudStream folder; the
  /// runtime holds no source of [plugin] or at [path]; no installed row
  /// names it; and the caller holds the lock, so no commit can make a row
  /// name it between the read and the delete. A switched-off plugin is never
  /// registered, so no release comes for its file. A delete that fails is
  /// left for a release or a later launch's sweep.
  ///
  /// It never throws: it runs after a written commit, and an action's
  /// outcome never turns on cleaning up (Ruling 2H-64). A read that fails is
  /// warned of by the plugin's label, and the file left the same way.
  Future<void> _deleteUnheld(ExtensionId plugin, String path) async {
    try {
      final root = catalogPathKey(_root().path);
      final target = catalogPathKey(path);
      if (!p.posix.isWithin(root, target)) return;
      final folded = _fold(target);
      final held = _heldFiles(plugin);
      if (held == null || held.contains(folded)) return;
      if ((await _currentFiles()).contains(folded)) return;
      await _deleteQuietly(File(path));
    } on Object catch (error) {
      _warn(
        'CloudStream: the file of ${plugin.label} was not deleted '
        '(${error.runtimeType}); a release or a later launch takes it',
      );
    }
  }

  /// After [plugin]'s update was written, its old file, from [before], when
  /// its row as the commit read it, [row], was switched off: deleted under
  /// [_deleteUnheld]'s guards, since no release comes for it (Ruling 2H-55).
  Future<void> _deleteOldIfOff(
    ExtensionId plugin,
    ExtensionPluginRecord? row,
    Map<ExtensionId, CloudStreamPluginSource> before,
  ) async {
    if (row == null || !row.installed || row.enabled) return;
    final old = before[plugin]?.filePath;
    if (old != null) await _deleteUnheld(plugin, old);
  }

  /// The files the runtime holds, folded: each registered source's, and,
  /// for [plugin], a token for its own registration, so a source of it at
  /// any path holds. Null when the runtime cannot be read, which holds
  /// every file.
  Set<String>? _heldFiles([ExtensionId? plugin]) {
    try {
      final held = <String>{};
      for (final source in _runtime().sources) {
        if (source.id == plugin) return null;
        held.add(_fold(catalogPathKey(source.filePath)));
      }
      return held;
    } on Object {
      return null;
    }
  }

  /// Whether [target]'s folder holds no case alias of it, a name equal to
  /// its own ignoring case but not exactly, once each alias that no
  /// installed row names ([named], folded) and the runtime holds no source
  /// at is deleted (Ruling 2H-55 I2). Call it under the lock, before a
  /// commit keeps a file at [target]: on a case-insensitive volume an alias
  /// stands for [target], so another plugin's leftover file would be kept as
  /// this one's. Only a file is deleted: an alias that is a folder or a link,
  /// or one named, held or not deleted, is kept and answers false, and the
  /// install is a name clash.
  Future<bool> _freeOfAliases(File target, Set<String> named) async {
    final folder = target.parent;
    final name = _nameOf(target);
    final key = _fold(name);
    try {
      if (!await folder.exists()) return true;
      final held = _heldFiles();
      var free = true;
      await for (final entity in folder.list(followLinks: false)) {
        final other = _nameOf(entity);
        if (other == name || _fold(other) != key) continue;
        final path = _fold(catalogPathKey(entity.path));
        if (entity is! File ||
            held == null ||
            held.contains(path) ||
            named.contains(path)) {
          free = false;
          continue;
        }
        await _deleteQuietly(entity);
        if (await entity.exists()) free = false;
      }
      return free;
    } on FileSystemException {
      return false;
    }
  }
}

/// [text] folded to one case, as `_fileKey` folds a file's name and a
/// case-insensitive volume reads one (Ruling 2H-55 I2).
String _fold(String text) => text.toLowerCase();

/// The last segment of [entity]'s path.
String _nameOf(FileSystemEntity entity) =>
    entity.uri.pathSegments.lastWhere((segment) => segment.isNotEmpty);

/// Deletes [entity] and what is in it, when it is there. A delete that fails
/// is left: an action's outcome never turns on cleaning up.
Future<void> _deleteQuietly(FileSystemEntity entity) async {
  try {
    if (await entity.exists()) await entity.delete(recursive: true);
  } on FileSystemException {
    // Left for a later launch's sweep.
  }
}
