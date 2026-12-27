/// Which of GitHub's machines build for iPhone, iPad and Mac.
///
/// The player's engine is made for Xcode 27, and 3.0 was tried with 27.3.
/// `macos-latest` has Xcode 26 and no newer one, so no workflow uses it, and all
/// of them take the same version.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

final Map<String, String> _workflows = {
  for (final file in Directory('.github/workflows').listSync())
    if (file is File && file.path.endsWith('.yml'))
      p.basename(file.path): file.readAsStringSync(),
};

void main() {
  test('every job for Apple runs on xcode-27', () {
    for (final MapEntry(key: name, value: text) in _workflows.entries) {
      expect(
        RegExp(r'''(?:os|runs-on)"?: *["']?(macos[\w-]*)''').allMatches(text),
        isEmpty,
        reason: name,
      );
    }
    final apple = {
      for (final MapEntry(key: name, value: text) in _workflows.entries)
        if (text.contains('xcode-27')) name,
    };
    expect(apple, {'ci.yml', 'go-artifacts.yml', 'preview.yml', 'release.yml'});
  });

  test('and takes the Xcode that the others take', () {
    final taken = <String>[];
    for (final MapEntry(key: name, value: text) in _workflows.entries) {
      final jobs = (loadYaml(text) as YamlMap)['jobs'] as YamlMap;
      for (final job in jobs.values.cast<YamlMap>()) {
        final steps = (job['steps'] as YamlList?)?.cast<YamlMap>() ?? const [];
        final picked = [
          for (final step in steps)
            if ('${step['uses']}'.startsWith('maxim-lobanov/setup-xcode@'))
              '${(step['with'] as YamlMap)['xcode-version']}',
        ];
        taken.addAll(picked);
        if (job['runs-on'] == 'xcode-27') {
          expect(picked, hasLength(1), reason: name);
        }
      }
    }
    // Two in ci.yml, preview.yml and release.yml each, one in go-artifacts.yml.
    expect(taken, List.filled(7, '27.3'));
  });

  test('nothing runs every day: between two pushes nothing changes', () {
    expect(
      {
        for (final MapEntry(key: name, value: text) in _workflows.entries)
          if (((loadYaml(text) as YamlMap)['on'] as YamlMap).containsKey(
            'schedule',
          ))
            name,
      },
      // Once a week: it looks whether other people's hosts still answer.
      {'compat.yml'},
    );
  });
}
