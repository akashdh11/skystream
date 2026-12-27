/// The links to files of this project on GitHub.
///
/// The branch there is called `master`. A link to a file on `main` opens
/// GitHub's page for something that isn't there, and an app that is out can't
/// be mended. `HEAD` is whatever branch is the project's own.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

final RegExp _link = RegExp(
  r'github\.com/akashdh11/skystream/(?:blob|tree|commits|raw)/([\w.-]+)(/[\w./-]+)?',
);

Iterable<File> _texts() sync* {
  yield* [File('README.md'), File('CHANGELOG.md')];
  for (final folder in ['lib', 'docs', 'Website', 'server', '.github']) {
    // docs/superpowers is this Mac's own, a link to another folder.
    yield* Directory(folder)
        .listSync(recursive: true, followLinks: false)
        .whereType<File>()
        .where(
          (file) =>
              const {
                '.dart',
                '.arb',
                '.md',
                '.html',
                '.js',
                '.yml',
                '.xml',
              }.contains(p.extension(file.path)) &&
              !file.path.contains('node_modules'),
        );
  }
}

void main() {
  test('name a branch and a file that are there', () {
    var seen = 0;
    final wrong = <String>[];
    for (final file in _texts()) {
      for (final link in _link.allMatches(file.readAsStringSync())) {
        seen++;
        final path = link[2]?.substring(1);
        final there =
            const {'HEAD', 'master'}.contains(link[1]) &&
            (path == null ||
                FileSystemEntity.typeSync(path) !=
                    FileSystemEntityType.notFound);
        if (!there) wrong.add('${file.path}: ${link[0]}');
      }
    }
    expect(seen, greaterThan(5));
    expect(wrong, isEmpty);
  });
}
