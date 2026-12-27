import 'dart:io';

import 'package:path/path.dart' as p;

import 'workspace.dart';

/// Which Dart files the new-code rules cover.
///
/// The scope is every Dart file under `lib/`, `test/`, `integration_test/`,
/// `test_driver/`, `tool/` and the workspace members, minus the v2 files listed
/// in `test/architecture/legacy_paths.txt`, and minus generated files. The kept
/// packages and the player's engines are outside it, but [engineFiles] has the
/// engines' files for the rules that hold for them too, and [appCodeFiles] has
/// all that ships.
///
/// Every path this class takes or returns is repo-relative with `/` separators,
/// on every platform, so one string matches the legacy list, the file tree and
/// the rules' own tables.
class CodeScope {
  CodeScope(this.root);

  /// The repository root.
  final Directory root;

  /// The v2 files the new-code rules skip: the paths in
  /// `test/architecture/legacy_paths.txt`, without its comment and blank lines.
  Set<String> get legacyPaths =>
      File(p.join(root.path, 'test', 'architecture', 'legacy_paths.txt'))
          .readAsLinesSync()
          .map((line) => line.trim())
          .where((line) => line.isNotEmpty && !line.startsWith('#'))
          .toSet();

  /// Every Dart file in the scanned folders, sorted. Tool output and generated
  /// files are left out.
  Iterable<String> dartFiles() => _dartFilesIn(_scanned);

  /// Every Dart file of the player's engines, sorted, without tool output and
  /// generated files.
  Iterable<String> engineFiles() => _dartFilesIn([
    for (final engine in kPlayerEnginePackages) 'packages/$engine',
  ]);

  Iterable<String> _dartFilesIn(List<String> folders) {
    final found = <String>[];
    void scan(Directory dir) {
      for (final entity in dir.listSync(followLinks: false)) {
        final path = _relative(entity);
        if (entity is Directory) {
          if (!_isToolOutput(path)) scan(entity);
        } else if (entity is File &&
            path.endsWith('.dart') &&
            !isGenerated(path)) {
          found.add(path);
        }
      }
    }

    for (final folder in folders) {
      final dir = Directory(p.join(root.path, folder));
      if (dir.existsSync()) scan(dir);
    }
    return found..sort();
  }

  /// [dartFiles] without the legacy paths: the files the new-code rules apply
  /// to.
  Iterable<String> newCodeFiles() {
    final legacy = legacyPaths;
    return dartFiles().where(
      (path) => !legacy.contains(path) && !isPlayerTerritory(path),
    );
  }

  /// [newCodeFiles] that ship in the app: under `lib/` and under the `lib/` of
  /// the runtime members.
  Iterable<String> newAppCodeFiles() =>
      newCodeFiles().where((path) => _appFolders.any(path.startsWith));

  /// Every Dart file that ships in the app, sorted, without generated files:
  /// under `lib/` and under the `lib/` of every package but `sky_test`. Those of
  /// [legacyPaths], the engines and the kept packages are in it, which the
  /// new-code rules skip.
  Iterable<String> appCodeFiles() => _dartFilesIn([
    'lib',
    for (final package in [
      ...kWorkspacePackages,
      ...kPlayerEnginePackages,
      ...kKeptPackages,
    ])
      if (package != 'sky_test') 'packages/$package/lib',
  ]);

  /// Whether [path] is builder or generator output: `*.g.dart`,
  /// `*.freezed.dart`, `*.drift.dart`, `*.mocks.dart` or `lib/l10n/generated/**`.
  static bool isGenerated(String path) =>
      path.startsWith('lib/l10n/generated/') ||
      _generatedSuffixes.any(path.endsWith);

  /// Whether [path] is in the torrents' package, which the new-code rules never
  /// touch. The player's own folders are held to them like any other.
  static bool isPlayerTerritory(String path) => _playerTerritory.any(
    (folder) => path == folder || path.startsWith('$folder/'),
  );

  static const _generatedSuffixes = [
    '.g.dart',
    '.freezed.dart',
    '.drift.dart',
    '.mocks.dart',
  ];

  static const _playerTerritory = ['packages/flutter_torrent_server'];

  static final _scanned = [
    'lib',
    'test',
    'integration_test',
    'test_driver',
    'tool',
    for (final member in kWorkspacePackages) 'packages/$member',
  ];

  /// Every member but `sky_test`, which is test support and does not ship.
  static final _appFolders = [
    'lib/',
    for (final member in kWorkspacePackages)
      if (member != 'sky_test') 'packages/$member/lib/',
  ];

  static final _packageBuild = RegExp(r'^packages/[^/]+/(example/)?build$');

  /// Tool output sits beside a package's sources: Flutter's `build/` in a
  /// package and in its example, and the Dart tool's `.dart_tool/`. A source
  /// folder that only has one of those names, such as `lib/build/`, is still
  /// source.
  static bool _isToolOutput(String folder) =>
      p.posix.basename(folder) == '.dart_tool' ||
      _packageBuild.hasMatch(folder);

  String _relative(FileSystemEntity entity) =>
      p.posix.joinAll(p.split(p.relative(entity.path, from: root.path)));
}
