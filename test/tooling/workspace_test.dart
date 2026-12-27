import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

import '../../tool/src/workspace.dart';

YamlMap _pubspec(String path) =>
    loadYaml(File(path).readAsStringSync()) as YamlMap;

void main() {
  test('the root declares exactly the workspace members', () {
    expect((_pubspec('pubspec.yaml')['workspace'] as YamlList).toList(), [
      for (final p in kWorkspacePackages) 'packages/$p',
    ]);
  });

  test('every member resolves from the workspace and is not published', () {
    for (final p in kWorkspacePackages) {
      final y = _pubspec('packages/$p/pubspec.yaml');
      expect(y['resolution'], 'workspace', reason: p);
      expect(y['publish_to'], 'none', reason: p);
      expect(y['name'], p);
    }
  });

  test('every player engine resolves on its own and implements the port', () {
    for (final p in kPlayerEnginePackages) {
      final y = _pubspec('packages/$p/pubspec.yaml');
      expect(y['name'], p);
      expect(y['resolution'], isNull, reason: p);
      expect(y['publish_to'], 'none', reason: p);
      final port =
          (y['dependencies'] as YamlMap)['sky_player_platform_interface'];
      expect((port as YamlMap)['path'], '../sky_player_platform_interface');
    }
  });

  test('tool/check.sh tests every member and engine, and analyses the engines '
      'on their own', () {
    final script = File('tool/check.sh').readAsStringSync();
    List<String> loop(String name) =>
        RegExp('for $name in (.*); do').firstMatch(script)![1]!.split(' ');
    expect(loop('engine'), kPlayerEnginePackages);
    expect(
      loop('p'),
      containsAll([...kWorkspacePackages, ...kPlayerEnginePackages]),
    );
  });

  test('the kept local packages stay path dependencies, not members', () {
    final deps = _pubspec('pubspec.yaml')['dependencies'] as YamlMap;
    for (final p in kKeptPackages) {
      expect((deps[p] as YamlMap)['path'], 'packages/$p', reason: p);
      expect(
        _pubspec('packages/$p/pubspec.yaml')['resolution'],
        isNull,
        reason: p,
      );
    }
  });

  test('the package config resolves every member to its folder', () {
    final config = jsonDecode(
      File('.dart_tool/package_config.json').readAsStringSync(),
    ) as Map<String, Object?>;
    final roots = {
      for (final e
          in (config['packages']! as List<Object?>)
              .cast<Map<String, Object?>>())
        e['name']: e['rootUri'],
    };
    for (final p in kWorkspacePackages) {
      expect(roots[p], '../packages/$p', reason: p);
    }
  });
}
