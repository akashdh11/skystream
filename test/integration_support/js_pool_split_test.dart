// The JS pool suite's split (plan 2K, Ruling 2K-25): one entry,
// `js_pool_test.dart`, and its support in part files beside it. CI's smoke
// legs give `flutter test` every `*_test.dart` file under integration_test/,
// subfolders included, as a test of its own, but for the folders they leave
// out: cloudstream/, clearance/, sign_in/, device/, perf/, core_loop/,
// titles/, home/, search/ and explore/ (.github/workflows/ci.yml).
// extensions/ is not among them, and a part is no library a test can run,
// so no part is named so, here or in a subfolder. A part shares its entry's
// library, its imports and its private names: the entry names each part,
// and each part names the entry.
import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

const _folder = 'integration_test/extensions';

/// The syntax tree of [name], a file's path under [_folder].
CompilationUnit _unitOf(String name) =>
    parseString(content: File('$_folder/$name').readAsStringSync()).unit;

/// Each Dart file under [folder], its subfolders included, as CI's find walks
/// it: the file's path under [folder], its parts joined by `/`, sorted.
List<String> _dartFilesUnder(String folder) => [
  for (final file in Directory(folder).listSync(recursive: true))
    if (file is File && file.path.endsWith('.dart'))
      p.posix.joinAll(p.split(p.relative(file.path, from: folder))),
]..sort();

void main() {
  test('integration_test/extensions and its subfolders hold two test files, '
      'and every other Dart file there is a part of js_pool_test.dart, which '
      'names it', () {
    final names = _dartFilesUnder(_folder);
    final tests = [
      for (final name in names)
        if (name.endsWith('_test.dart')) name,
    ];
    final others = [
      for (final name in names)
        if (!name.endsWith('_test.dart')) name,
    ];

    expect(tests, ['js_pool_test.dart', 'quickjs_apple_smoke_test.dart']);
    // The four parts, by name: a folder with no part would pass every check
    // below.
    expect(others, [
      'js_pool_catalog.dart',
      'js_pool_nuvio.dart',
      'js_pool_rig.dart',
      'js_pool_scripts.dart',
    ]);
    for (final other in others) {
      expect(
        _unitOf(other).directives.firstOrNull?.toSource(),
        "part of 'js_pool_test.dart';",
        reason: '$other is a part of the entry',
      );
    }
    expect(
      [
        for (final directive in _unitOf('js_pool_test.dart').directives)
          if (directive is PartDirective) directive.toSource(),
      ]..sort(),
      [for (final other in others) "part '$other';"],
      reason: 'the entry names each part, and no other file',
    );
  });

  // The folder above has no subfolder, so only a folder of the test's own
  // shows the listing walks into one (Ruling 2K-45, m2): a listing of the
  // top alone would pass the case above, and miss a subfolder's test file
  // that CI's smoke legs run.
  test('the listing walks into subfolders, as find does, and names each file '
      'by its path under the folder', () {
    final folder = Directory.systemTemp.createTempSync('js_pool_split_');
    addTearDown(() => folder.deleteSync(recursive: true));
    File(p.join(folder.path, 'sub', 'x_test.dart')).createSync(recursive: true);
    expect(_dartFilesUnder(folder.path), ['sub/x_test.dart']);
  });
}
