// What stands for the address of a repository that a person removed is made in
// one place, and asked about in one place (plan 6C, 6C-R20). A second hash would
// be another one the day one of them changes, and a comparison of a removed row
// with an address never holds: the repository would come back.
//
// The rules read code: comment lines are left out. The files are the ones
// CodeScope gives (tool/src/code_scope.dart).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../../tool/src/code_scope.dart';

const _owner = 'packages/sky_data/lib/src/extensions/removed_address.dart';

/// The files that compare the `url` of a repository's row with an address, how
/// often, and why it is no removed one's. Whoever wants the row at an address
/// asks `ExtensionRepositoryStore.at` or `withListing`, or `repositoryAt`.
const _comparing = {
  // The one place.
  _owner: 2,
  // Its writer, which moves the rows: is it the same row?
  'packages/sky_data/lib/src/stores/removed_repositories.dart': 2,
  // Another active one with the same slug.
  'packages/sky_data/lib/src/stores/nuvio_shares.dart': 1,
  // The active one that a pass was asked for.
  'packages/sky_extensions/lib/src/catalog/catalog_pass_run.dart': 1,
  // A row that the batch has just added; and active ones: the one that is to be
  // removed, and those that stay.
  'packages/sky_extensions/lib/src/catalog/skystream_catalog.dart': 6,
  // The same; and the active one that an extension is installed from.
  'packages/sky_extensions/lib/src/catalog/cloudstream_catalog.dart': 2,
  // The same; the active one that a pass was asked for; and one on a page.
  'packages/sky_extensions/lib/src/catalog/nuvio_catalog.dart': 3,
  // The installs that are under way from the one that is given up.
  'lib/features/extensions/application/hub_controller.dart': 1,
  // A Stremio add-on that is removed is forgotten whole (6G-R8), but for the
  // app's own, whose addresses are everybody's.
  'packages/sky_extensions/lib/src/catalog/stremio_addon_catalog.dart': 6,
};

/// Every hand-written file of the app and its packages, with its code: its lines
/// but its comments.
Map<String, String> _code() {
  final root = Directory.current;
  return {
    for (final path in CodeScope(root).dartFiles())
      if (path.startsWith('lib/') ||
          path.startsWith('packages/') && path.contains('/lib/'))
        path: [
          for (final line in File(p.join(root.path, path)).readAsLinesSync())
            if (!line.trimLeft().startsWith('//')) line,
        ].join('\n'),
  };
}

/// Where [pattern] stands in [code], and how often.
Map<String, int> _counts(Map<String, String> code, Pattern pattern) => {
  for (final MapEntry(key: path, value: text) in code.entries)
    if (pattern.allMatches(text).length case final count when count > 0)
      path: count,
};

void main() {
  final code = _code();

  test('the guard reads the file it is about', () {
    expect(code.keys, contains(_owner));
  });

  test('one file knows what stands for a removed address', () {
    expect(_counts(code, RegExp("['\"]removed:")), {_owner: 1});
  });

  test('one file makes a hash of what an address compares as', () {
    final hashed = RegExp(
      r'sha\d+\s*\.convert\(\s*utf8\s*\.encode\(\s*addressKeyOf\(',
    );
    expect(_counts(code, hashed), {_owner: 1});
  });

  test('nobody else looks for a removed row by its address', () {
    // `row.url == url`, `entry.row.url != url`, `url == row.url`, `repo.url ==`.
    const rows = '(?:row|other|repo|repository|own|there|view|one)';
    final compared = RegExp(
      '\\b$rows\\.url\\s*[=!]=|[=!]=\\s*(?:\\w+\\.)?$rows\\.url\\b',
    );
    final files = {
      for (final MapEntry(:key, :value) in code.entries)
        if (value.contains('ExtensionRepository') ||
            value.contains('extension_repositories'))
          key: value,
    };
    // A record's own `==` compares its fields.
    final found = _counts(files, compared)
      ..remove('packages/sky_data/lib/src/stores/extension_records.dart');
    expect(found, _comparing);
  });
}
