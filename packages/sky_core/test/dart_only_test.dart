import 'dart:io';

import 'package:test/test.dart';

void main() {
  test('sky_core imports no Flutter library', () {
    final flutterImport = RegExp(
      r'''^\s*(import|export)\s+['"](package:flutter|dart:ui)''',
    );
    final offenders = <String>[
      for (final file in Directory(
        'lib',
      ).listSync(recursive: true).whereType<File>())
        if (file.path.endsWith('.dart'))
          for (final line in file.readAsLinesSync())
            if (flutterImport.hasMatch(line)) '${file.path}: $line',
    ];
    expect(offenders, isEmpty);
  });
  test('the pubspec depends on no Flutter SDK package', () {
    expect(
      File('pubspec.yaml').readAsStringSync(),
      isNot(contains('sdk: flutter')),
    );
  });
}
