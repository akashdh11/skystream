// The sources list as data has no widget and no `BuildContext` (phase 4,
// contract 1). mpv draws the player's controls on Windows and Linux, so that
// side shows the same list from these files alone.
//
// The rule reads imports and exports: a file that reaches no library that
// draws can name none of its types. It follows the app's own files, so a
// widget cannot come in by way of a helper, and stops at the generated
// localizations: those import the widgets library for their own delegate, and
// a data file only reads their texts.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'support/dart_sources.dart';
import 'support/layering_rules.dart' show Violation;

/// The files that hold the list as data.
const _dataFiles = [
  'lib/common/sources/quiet_line.dart',
  'lib/common/sources/source_filter.dart',
  'lib/common/sources/source_labels.dart',
  'lib/common/sources/source_link.dart',
  'lib/common/sources/source_row.dart',
];

/// What gen-l10n writes.
const _generated = 'lib/l10n/generated/';

/// The packages that draw, or hand out what does.
const _drawing = [
  'flutter',
  'material_ui',
  'cupertino_ui',
  'nightfall',
  'flutter_riverpod',
];

/// Whether [uri] is a library that draws. Of Flutter's, `foundation.dart`
/// alone does not.
bool _draws(String uri) =>
    uri == 'dart:ui' ||
    uri != 'package:flutter/foundation.dart' &&
        _drawing.any((package) => uri.startsWith('package:$package/'));

/// Every import or export of a library that draws in [paths] and in each file
/// of the app they reach, read by [read].
List<Violation> _findings(
  Iterable<String> paths,
  SourceFile Function(String path) read,
) {
  final found = <Violation>[];
  final seen = <String>{...paths};
  final left = [...paths];
  while (left.isNotEmpty) {
    final path = left.removeLast();
    for (final directive in directivesOf(read(path))) {
      if (_draws(directive.uri)) {
        found.add(
          Violation(
            rule: 'source-data-draws',
            path: path,
            line: directive.line,
            detail:
                '${directive.isExport ? 'exports' : 'imports'} '
                '${directive.uri}; the sources list\'s data is plain Dart',
          ),
        );
      }
      final target = directive.target;
      if (target != null &&
          target.startsWith('lib/') &&
          !target.startsWith(_generated) &&
          seen.add(target)) {
        left.add(target);
      }
    }
  }
  return found;
}

void main() {
  test('the sources list\'s data uses no widget and no BuildContext', () {
    expect(
      _findings(
        _dataFiles,
        (path) => parseSource(path, File(path).readAsStringSync()),
      ),
      isEmpty,
    );
  });

  group('the rule finds', () {
    /// How many findings a data file with [code] gives, beside [others].
    int hits(String code, [Map<String, String> others = const {}]) {
      const path = 'lib/common/sources/source_row.dart';
      final files = {path: code, ...others};
      return _findings([
        path,
      ], (path) => parseSource(path, files[path]!)).length;
    }

    test('an import or an export of a library that draws', () {
      for (final uri in [
        'package:flutter/widgets.dart',
        'package:flutter/services.dart',
        'package:material_ui/material_ui.dart',
        'package:cupertino_ui/cupertino_ui.dart',
        'package:nightfall/nightfall.dart',
        'package:flutter_riverpod/flutter_riverpod.dart',
        'dart:ui',
      ]) {
        expect(hits("import '$uri' show BuildContext;"), 1, reason: uri);
        expect(hits("export '$uri';"), 1, reason: uri);
      }
    });

    test('one behind another file of the app, once', () {
      const helper = {
        'lib/common/a.dart': "import 'b.dart';",
        'lib/common/b.dart':
            "import 'a.dart';\nimport 'package:flutter/widgets.dart';",
      };
      expect(
        hits(
          "import 'package:skystream/common/a.dart';\nimport '../b.dart';",
          helper,
        ),
        1,
      );
    });

    test('nothing in plain Dart, in the localizations or in a comment', () {
      expect(
        hits(
          "import 'dart:convert';\n"
          "import 'package:flutter/foundation.dart' show immutable;\n"
          "import 'package:sky_core/sky_core.dart';\n"
          "import 'package:skystream/l10n/generated/app_localizations.dart';\n"
          "// import 'package:flutter/widgets.dart';\n",
        ),
        0,
      );
    });
  });
}
