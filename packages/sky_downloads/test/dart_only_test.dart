// The engine runs in an isolate, and one day in a process without a screen. So
// it is plain Dart: no Flutter, no plugin, no dart:ui.

import 'dart:io';

import 'package:test/test.dart';

/// What the package may use, its own library among it.
const _allowed = {
  'sky_downloads',
  'sky_core',
  'sky_net',
  'clock',
  'collection',
  'ffi',
  'meta',
  'path',
};

void main() {
  test('the library imports nothing but Dart and what is allowed', () {
    final directive = RegExp(
      r'''(?:\bimport|\bexport|\bif\s*\([^)]*\))\s*['"](dart|package):([^/'"]+)''',
    );
    final found = <String>{};
    for (final file
        in Directory('lib')
            .listSync(recursive: true)
            .whereType<File>()
            .where((file) => file.path.endsWith('.dart'))) {
      for (final match in directive.allMatches(file.readAsStringSync())) {
        final name = match[2]!;
        found.add(name);
        expect(
          match[1] == 'dart' ? name != 'ui' : _allowed.contains(name),
          isTrue,
          reason: '${file.path}: ${match[0]}',
        );
      }
    }
    // It read something.
    expect(found, containsAll(['io', 'sky_net', 'meta']));
  });

  test('the pubspec lists only what is allowed, and no SDK package', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, isNot(contains('sdk: flutter')));
    final dependencies = pubspec
        .split('\ndependencies:\n')
        .last
        .split('\ndev_dependencies:\n')
        .first;
    final names = [
      for (final line in dependencies.split('\n'))
        if (RegExp(r'^  (\w+):').firstMatch(line) case final match?) match[1]!,
    ];
    expect(names, contains('sky_net'));
    expect(_allowed, containsAll(names));
  });
}
