// The files that import `lib/core/storage/storage_service.dart` may only get
// fewer (plan 1I, Ruling 14).
//
// `StorageService` is what is left of v2's storage: the few members the player
// keeps the history and the marks through, over sky_data's stores. New code
// does not take that seam: it takes the stores. `kStorageServiceImporters` is
// the set of `lib/` files that import the seam, and the test fails in both
// directions:
//  - a file that imports it and is not listed: new code must use sky_data;
//  - a listed file that no longer imports it, or is gone: remove it from
//    kStorageServiceImporters.
// A task that deletes or rewrites a caller removes its line here. No task adds
// one.
//
// An importer is found by what its directive resolves to, not by its text.
// `package:skystream/core/storage/storage_service.dart` and every relative path
// to the file are one file, an export counts as an import, and so does the
// choice of a conditional import. `plugin_storage_service.dart` is another
// file.
//
// The scan reads every Dart file under `lib/`. The v2 files that the new-code
// rules skip are the ones that import the seam, so they are read.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../../tool/src/code_scope.dart';
import 'support/dart_sources.dart';

/// The seam: the file this guard counts the importers of.
const _storageService = 'lib/core/storage/storage_service.dart';

/// The `lib/` files that import `storage_service.dart`. The set only shrinks: a
/// line goes when its file stops importing the seam or is deleted, and no line
/// is added.
const kStorageServiceImporters = <String>{
  // The adapters, which the player keeps its history and its marks through.
  'lib/core/storage/episode_watch_repository.dart',
  'lib/core/storage/history_repository.dart',
  // It reads the names of two keys.
  'lib/features/settings/presentation/player_settings_provider.dart',
};

/// The directives of the source text [source] of the file at the repo path
/// [path] that import or export [target], a repo path, in source order. A
/// directive is one URI, so a conditional import gives one for each of its
/// choices that is [target].
List<Directive> scanSource(
  String path,
  String source, {
  String target = _storageService,
}) => [
  for (final directive in directivesOf(parseSource(path, source)))
    if (directive.target == target) directive,
];

/// The paths among [sources], a map from repo path to source text, whose files
/// import or export [target].
Set<String> importersIn(Map<String, String> sources, String target) => {
  for (final MapEntry(key: path, value: source) in sources.entries)
    if (scanSource(path, source, target: target).isNotEmpty) path,
};

/// The Dart files the ratchet reads, under `lib/` of the repository at [root],
/// the current directory unless given: v2 files included, generated files
/// excluded.
List<String> libPaths({Directory? root}) =>
    CodeScope(root ?? Directory.current)
        .dartFiles()
        .where((path) => path.startsWith('lib/'))
        .toList();

/// The files among [libPaths] of the repository at [root] that import or export
/// [target], a repo path.
Set<String> filesImporting(String target, {Directory? root}) {
  final repo = root ?? Directory.current;
  return importersIn({
    for (final path in libPaths(root: repo))
      path: File(p.join(repo.path, path)).readAsStringSync(),
  }, target);
}

/// What is wrong between [now], the files that import the seam, and [listed],
/// the files the ratchet knows about: one line for each file that is wrong.
/// The files that import the seam and are not listed come first, then the
/// listed files that do not import it, each in path order. Nothing when the two
/// agree.
List<String> ratchetProblems(Set<String> now, Set<String> listed) => [
  for (final path in now.difference(listed).toList()..sort())
    '$path imports $_storageService and is not in kStorageServiceImporters: '
        'new code must use sky_data',
  for (final path in listed.difference(now).toList()..sort())
    '$path no longer imports $_storageService: '
        'remove it from kStorageServiceImporters '
        '(test/architecture/storage_service_importers_test.dart)',
];

/// The import of the seam, for the cases below.
const _seam = "import 'package:skystream/core/storage/storage_service.dart';";

// The table is data, one case to a line. `dart format` would break every case
// into four lines.
// dart format off

/// The cases of the scanner: the path of a file, the code in it, how many of
/// its directives are the seam, and the form, which names the test.
final _cases = <(String path, String code, int hits, String form)>[
  // The seam, imported with package:skystream and with every relative path
  ('lib/app/x.dart', _seam, 1, 'a package:skystream import'),
  ('lib/core/storage/x.dart', "import 'storage_service.dart';", 1, 'a relative import from its own folder'),
  ('lib/core/storage/x.dart', "import './storage_service.dart';", 1, 'a relative import with ./'),
  ('lib/core/providers/x.dart', "import '../storage/storage_service.dart';", 1, 'a relative import from a sibling folder'),
  ('lib/features/skip/data/x.dart', "import '../../../core/storage/storage_service.dart';", 1, 'a relative import up to lib/'),
  ('lib/features/skip/data/x.dart', "import '../../../../core/storage/storage_service.dart';", 1, 'a relative import that climbs past lib/, as v2 wrote it'),
  ('lib/main.dart', "import 'core/storage/storage_service.dart';", 1, 'lib/main.dart, relative'),
  ('lib/app/x.dart', 'import "package:skystream/core/storage/storage_service.dart" as storage;', 1, 'double quotes and a prefix'),
  ('lib/app/x.dart', "import 'package:skystream/core/storage/storage_service.dart' show StorageService;", 1, 'a show list'),
  ('lib/app/x.dart', "import 'package:skystream/core/storage/storage_service.dart' hide StorageService;", 1, 'a hide list'),
  ('lib/app/x.dart', "import\n    'package:skystream/core/storage/storage_service.dart'\n    as storage;", 1, 'broken over lines'),
  ('lib/app/x.dart', "import /* v2 */ 'package:skystream/core/storage/storage_service.dart';", 1, 'a comment inside the directive'),
  ('lib/app/x.dart', "export 'package:skystream/core/storage/storage_service.dart';", 1, 'an export'),
  ('lib/core/storage/x.dart', "export 'storage_service.dart' show StorageService;", 1, 'a relative export'),
  ('lib/app/x.dart', "import 'src/stub.dart' if (dart.library.io) 'package:skystream/core/storage/storage_service.dart';", 1, 'a conditional import, the seam in the if'),
  ('lib/core/storage/x.dart', "import 'storage_service.dart' if (dart.library.js_interop) 'src/web.dart';", 1, 'a conditional import, the seam as the default'),
  ('lib/app/x.dart', "import 'src/stub.dart'\n    if (dart.library.io) 'src/io.dart'\n    if (dart.library.js_interop) 'package:skystream/core/storage/storage_service.dart';", 1, 'a conditional import over lines'),
  ('lib/app/x.dart', "$_seam\nexport 'package:skystream/core/storage/storage_service.dart';", 2, 'an import and an export are two directives'),

  // Other files, near and far
  ('lib/app/x.dart', "import 'package:skystream/core/extensions/services/plugin_storage_service.dart';", 0, 'plugin_storage_service.dart, by a package:skystream import'),
  ('lib/core/extensions/extension_manager.dart', "import 'services/plugin_storage_service.dart';", 0, 'plugin_storage_service.dart, relative, as extension_manager.dart writes it'),
  ('lib/core/storage/x.dart', "import 'secure_token_storage.dart';", 0, 'another file of the folder'),
  ('lib/app/x.dart', "import 'package:skystream/core/storage/history_repository.dart';", 0, 'an adapter, which wraps the seam'),
  ('lib/features/search/x.dart', "import 'storage_service.dart';", 0, 'a storage_service.dart in another folder'),
  ('lib/core/storage/x.dart', "import '../storage_service.dart';", 0, 'one folder up'),
  ('lib/features/a/b/x.dart', "import '../../core/storage/storage_service.dart';", 0, "a relative path with the file's own tail that lands in another folder"),
  ('lib/app/x.dart', "import 'package:sky_data/core/storage/storage_service.dart';", 0, "the file's own tail in another package"),
  ('lib/app/x.dart', "import 'package:sky_data/storage_service.dart';", 0, 'a storage_service.dart in another package'),
  ('lib/app/x.dart', "import 'package:sky_data/sky_data.dart';", 0, 'sky_data, the replacement'),
  ('lib/app/x.dart', "// $_seam\n/// $_seam\n/* $_seam */", 0, 'in comments'),
  ('lib/app/x.dart', 'const s = "$_seam";', 0, 'in a string'),
  ('lib/app/x.dart', "const s = '''\n$_seam\n''';", 0, 'in a multi-line string'),
];

// dart format on

void main() {
  // The tree is read once, by the first test that needs it.
  late final importers = filesImporting(_storageService);

  test('StorageService importers only shrink', () {
    final problems = ratchetProblems(importers, kStorageServiceImporters);
    expect(problems, isEmpty, reason: problems.join('\n'));
  });

  test('the scan reads every Dart file under lib/, v2 files and the player '
      'included', () {
    final scanned = libPaths();
    expect(scanned.where((path) => !path.startsWith('lib/')), isEmpty);
    expect(scanned, contains('lib/main.dart'));
    // The v2 files are the callers, so the scan must not skip them.
    final legacy = CodeScope(Directory.current).legacyPaths;
    expect(
      scanned,
      containsAll(legacy.where((path) => path.startsWith('lib/'))),
    );
    expect(
      scanned,
      contains('lib/features/player/presentation/screen/player_screen.dart'),
    );
  });

  test('a file that imports the seam is reported, wherever in lib/ it is', () {
    final root = Directory.systemTemp.createTempSync('importers_');
    addTearDown(() => root.deleteSync(recursive: true));
    final tree = {
      // The player: a package: import, and a relative one from another folder.
      'lib/features/player/presentation/player_screen.dart': _seam,
      'lib/features/player/data/x.dart':
          "import '../../../core/storage/storage_service.dart';",
      // Its path is in no real repository, so a read of the current directory
      // would find nothing.
      'lib/core/storage/planted_caller.dart': "import 'storage_service.dart';",
      // Outside lib/, where tests import the seam freely.
      'test/features/player/x_test.dart': _seam,
    };
    for (final MapEntry(key: path, value: code) in tree.entries) {
      File(p.join(root.path, path))
        ..createSync(recursive: true)
        ..writeAsStringSync(code);
    }
    expect(filesImporting(_storageService, root: root), {
      'lib/core/storage/planted_caller.dart',
      'lib/features/player/data/x.dart',
      'lib/features/player/presentation/player_screen.dart',
    });
  });

  test('the wiring of sky_data imports sky_data, not the seam, and is not '
      'listed', () {
    const wiring = 'lib/common/data/data_providers.dart';
    expect(File(wiring).existsSync(), isTrue);
    expect(importers, isNot(contains(wiring)));
    expect(kStorageServiceImporters, isNot(contains(wiring)));
    // Were it listed, the ratchet would ask for the line to go.
    expect(ratchetProblems(importers, {...kStorageServiceImporters, wiring}), [
      allOf(
        startsWith('$wiring '),
        contains('remove it from kStorageServiceImporters'),
      ),
    ]);
  });

  test('the scanner catches a planted offender', () {
    // A package:skystream import and a relative one name the same file.
    for (final (path, code) in [
      ('lib/app/x.dart', _seam),
      ('lib/core/storage/x.dart', "import 'storage_service.dart';"),
    ]) {
      expect(scanSource(path, code).map((d) => d.target), [
        _storageService,
      ], reason: path);
    }
    // plugin_storage_service.dart is another file.
    expect(
      scanSource(
        'lib/core/extensions/extension_manager.dart',
        "import 'services/plugin_storage_service.dart';",
      ),
      isEmpty,
    );
    expect(
      scanSource(
        'lib/app/x.dart',
        "import 'package:skystream/core/extensions/services/plugin_storage_service.dart';",
      ),
      isEmpty,
    );
  });

  group('the scanner', () {
    for (final (path, code, hits, form) in _cases) {
      test(
        '$hits, $form',
        () => expect(scanSource(path, code), hasLength(hits), reason: path),
      );
    }

    test('names the line of the URI and the file it resolves to', () {
      final found = scanSource(
        'lib/core/providers/x.dart',
        "import 'dart:io';\n\nimport '../storage/storage_service.dart';\n",
      ).single;
      expect(found.line, 3);
      expect(found.uri, '../storage/storage_service.dart');
      expect(found.target, _storageService);
      expect(found.isExport, isFalse);
    });

    test('takes the file to look for', () {
      const adapter = 'lib/core/storage/history_repository.dart';
      const code =
          "import 'package:skystream/core/storage/history_repository.dart';";
      expect(scanSource('lib/app/x.dart', code), isEmpty);
      expect(scanSource('lib/app/x.dart', code, target: adapter), hasLength(1));
      final files = {'lib/app/x.dart': code};
      expect(importersIn(files, _storageService), isEmpty);
      expect(importersIn(files, adapter), {'lib/app/x.dart'});
      expect(filesImporting('lib/no/such/file.dart'), isEmpty);
    });
  });

  group('the ratchet', () {
    const other = "import 'package:sky_data/sky_data.dart';";

    test('is quiet when the list is the set of importers', () {
      final now = importersIn({
        'lib/a.dart': _seam,
        'lib/b.dart': "import 'core/storage/storage_service.dart';",
        'lib/c.dart': other,
      }, _storageService);
      expect(now, {'lib/a.dart', 'lib/b.dart'});
      expect(ratchetProblems(now, {'lib/a.dart', 'lib/b.dart'}), isEmpty);
    });

    test('fails a file that imports the seam and is not listed', () {
      final now = importersIn({
        'lib/app/x.dart': _seam,
        'lib/old.dart': _seam,
      }, _storageService);
      final problems = ratchetProblems(now, {'lib/old.dart'});
      expect(problems, hasLength(1));
      expect(
        problems.single,
        allOf(
          startsWith('lib/app/x.dart '),
          contains('new code must use sky_data'),
        ),
      );
    });

    test('fails a listed file that no longer imports the seam', () {
      // lib/old.dart still exists, and takes sky_data now.
      final now = importersIn({
        'lib/kept.dart': _seam,
        'lib/old.dart': other,
      }, _storageService);
      final problems = ratchetProblems(now, {'lib/kept.dart', 'lib/old.dart'});
      expect(problems, hasLength(1));
      expect(
        problems.single,
        allOf(
          startsWith('lib/old.dart '),
          contains('remove it from kStorageServiceImporters'),
        ),
      );
    });

    test('fails a listed file that is gone', () {
      final now = importersIn({'lib/kept.dart': _seam}, _storageService);
      final problems = ratchetProblems(now, {
        'lib/kept.dart',
        'lib/deleted.dart',
      });
      expect(problems, [
        allOf(
          startsWith('lib/deleted.dart '),
          contains('remove it from kStorageServiceImporters'),
        ),
      ]);
    });

    test('fails both ways at once, the new importers first, each sorted', () {
      // Neither in path order nor in its reverse as they are given.
      final problems = ratchetProblems(
        {'lib/m_new.dart', 'lib/z_new.dart', 'lib/a_new.dart'},
        {'lib/m_gone.dart', 'lib/z_gone.dart', 'lib/a_gone.dart'},
      );
      expect(
        [for (final p in problems) p.split(' ').first],
        [
          'lib/a_new.dart',
          'lib/m_new.dart',
          'lib/z_new.dart',
          'lib/a_gone.dart',
          'lib/m_gone.dart',
          'lib/z_gone.dart',
        ],
      );
    });
  });
}
