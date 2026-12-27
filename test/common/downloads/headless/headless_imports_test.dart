// Plan 5C, R3: the engine without a screen has no plugins, and opens no store,
// no extension and no player. Whatever its code imports is compiled into it and
// could use one, so the imports are followed, through every package but
// Flutter's own.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import '../../../architecture/support/dart_sources.dart';

const _entry = 'lib/common/downloads/headless/headless.dart';
const _package = 'packages/sky_downloads/lib/sky_downloads.dart';

/// What Flutter brings along. It has a plugin nowhere.
const _ofFlutter = {'flutter', 'flutter_localizations', 'sky_engine'};

/// The folder of each package that this repo is built with.
final Map<String, String> _folders = () {
  final file = File('.dart_tool/package_config.json');
  final config = jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
  return {
    for (final package in config['packages']! as List<Object?>)
      if (package case {
        'name': final String name,
        'rootUri': final String root,
      })
        name: p.normalize(
          p.fromUri(p.toUri(file.absolute.path).resolve('$root/')),
        ),
  };
}();

/// The files that [from] imports, theirs, and so on, each with the way to it.
Map<String, String> _reachedFrom(String from) {
  final found = {from: from};
  final open = [from];
  while (open.isNotEmpty) {
    final path = open.removeLast();
    // A fragment of another file has the imports of that one.
    for (final directive in directivesOf(loadSources([path]).single)) {
      final Directive(:uri, :target) = directive;
      final String next;
      // An empty one names the file itself, as generated bindings do.
      if (target == null || uri.isEmpty) continue;
      if (target.startsWith('package:')) {
        final [name, ...rest] = p.posix.split(uri.substring('package:'.length));
        if (_ofFlutter.contains(name)) continue;
        next = p.joinAll([_folders[name]!, 'lib', ...rest]);
      } else {
        next = target;
      }
      if (found.containsKey(next)) continue;
      found[next] = '${found[path]}\n  $next';
      open.add(next);
    }
  }
  return found;
}

/// The package of a file, as [_reachedFrom] names it.
String _packageOf(String path) {
  if (!p.isAbsolute(path)) {
    return path.startsWith('packages/') ? p.split(path)[1] : 'skystream';
  }
  return _folders.entries.firstWhere((it) => p.isWithin(it.value, path)).key;
}

/// Whether it brings native code by a build hook, as a database does. It is no
/// plugin then, and works here all the same.
bool _hasHook(String name) =>
    Directory(p.join(_folders[name]!, 'hook')).existsSync();

bool _isPlugin(String name) {
  final spec = loadYaml(
    File(p.join(_folders[name]!, 'pubspec.yaml')).readAsStringSync(),
  );
  return switch (spec) {
    {'flutter': {'plugin': _}} => true,
    _ => false,
  };
}

void main() {
  test('nothing leads from the engine without a screen to a plugin, a store, '
      'an extension or the player', () {
    for (final from in [_entry, _package]) {
      final reached = _reachedFrom(from);
      for (final MapEntry(key: path, value: way) in reached.entries) {
        final name = _packageOf(path);
        final reason = 'It comes by this way:\n$way';
        expect(
          name,
          isNot(
            anyOf(
              'sky_data',
              'drift',
              'sqlite3',
              'sky_extensions',
              startsWith('sky_player'),
              contains('riverpod'),
            ),
          ),
          reason: reason,
        );
        expect(path, isNot(startsWith('lib/features/')), reason: reason);
        if (name == 'skystream') continue;
        expect(_isPlugin(name), isFalse, reason: reason);
        expect(_hasHook(name), isFalse, reason: reason);
      }
      // It has followed something.
      expect(reached.keys, contains('packages/sky_net/lib/sky_net.dart'));
    }
  });

  test('a plugin is known by its pubspec', () {
    expect(_isPlugin('connectivity_plus'), isTrue);
    expect(_isPlugin('path_provider_android'), isTrue);
    expect(_isPlugin('intl'), isFalse);
    // The one that the app has beside its engine.
    expect(
      _reachedFrom('lib/common/downloads/own_engine.dart').keys.map(_packageOf),
      contains('connectivity_plus'),
    );
  });

  test('a package with native code of its own is known by its hook', () {
    expect(_hasHook('sqlite3'), isTrue);
    expect(_hasHook('drift'), isFalse);
    expect(_isPlugin('sqlite3'), isFalse);
  });

  test('the app has it in it, or Kotlin would not find its entry', () {
    expect(_reachedFrom('lib/main.dart'), contains(_entry));
    expect(
      File(_entry).readAsStringSync(),
      contains("@pragma('vm:entry-point')\nFuture<void> downloadsMain("),
    );
  });
}
