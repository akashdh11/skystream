import 'dart:io';

import 'package:path/path.dart' as p;

/// The Runner target's build configurations in [pbxproj], the text of a
/// `project.pbxproj`: each configuration's name → its build settings, plus the
/// key `base` for its base xcconfig's file name when it has one.
///
/// A setting whose value is a list (`LD_RUNPATH_SEARCH_PATHS = (…);`) comes
/// back as its items joined by spaces. What the base xcconfig sets is not here;
/// [xcconfigValue] reads that.
Map<String, Map<String, String>> runnerConfigurations(String pbxproj) =>
    targetConfigurations(pbxproj, 'Runner');

/// The build configurations of the native target named [target] in
/// [pbxproj], in the shape [runnerConfigurations] gives the Runner's. It
/// throws unless the project has exactly one target of that name.
Map<String, Map<String, String>> targetConfigurations(
  String pbxproj,
  String target,
) {
  final project = _Project(pbxproj);
  return {
    for (final config in project.configurationsOf(target))
      config['name']! as String: {
        for (final MapEntry(:key, :value)
            in (config['buildSettings']! as Map<String, Object>).entries)
          key: value is List ? value.join(' ') : value as String,
        if (config['baseConfigurationReference'] case final String base)
          'base': p.posix.basename(project.objects[base]!['path']! as String),
      },
  };
}

/// Where the base xcconfig of each of the Runner target's configurations in
/// [pbxproj] lives: configuration name → its path relative to the folder that
/// holds `Runner.xcodeproj`.
///
/// The path is resolved through the groups the file sits in, as Xcode resolves
/// it: a file in a group that has no `path` of its own is relative to that
/// group's parent, which is why iOS's Flutter group stores its files as
/// `Flutter/Debug.xcconfig`.
Map<String, String> runnerBasePaths(String pbxproj) {
  final project = _Project(pbxproj);
  return {
    for (final config in project.configurationsOf('Runner'))
      if (config['baseConfigurationReference'] case final String base)
        config['name']! as String: project.pathOf(base),
  };
}

/// The value Xcode gives [key] from the xcconfig at [path]: its last
/// unconditional assignment, with each `#include` and `#include?` file read in
/// place, relative to the file that includes it.
///
/// A missing `#include?` file is skipped, as Xcode skips it, and a missing
/// `#include` file throws. So does a [key] that nothing sets.
String xcconfigValue(String path, String key) =>
    _xcconfigValue(path, key) ??
    (throw StateError(
      '$path does not set $key, nor does any file it includes.',
    ));

final _include = RegExp(r'^\s*#include(\?)?\s*"([^"]+)"');
final _assignment = RegExp(r'^\s*(\w+)\s*=(.*)$');

String? _xcconfigValue(String path, String key) {
  String? value;
  for (final line in File(path).readAsLinesSync()) {
    if (_include.firstMatch(line) case final include?) {
      final included = p.join(p.dirname(path), include[2]);
      if (include[1] == null || File(included).existsSync()) {
        value = _xcconfigValue(included, key) ?? value;
      }
    } else if (_assignment.firstMatch(line.split('//').first)
        case final assignment? when assignment[1] == key) {
      value = assignment[2]!.trim();
    }
  }
  return value;
}

/// A parsed `project.pbxproj`.
class _Project {
  _Project(String pbxproj) {
    final root = _Plist(pbxproj).parse() as Map<String, Object>;
    objects = {
      for (final MapEntry(:key, :value)
          in (root['objects']! as Map<String, Object>).entries)
        key: value as Map<String, Object>,
    };
    for (final MapEntry(key: id, value: object) in objects.entries) {
      for (final child in object['children'] as List? ?? const []) {
        _parents[child as String] = id;
      }
    }
  }

  /// Every object in the file, by its ID.
  late final Map<String, Map<String, Object>> objects;

  /// The group that lists each file or group among its children.
  final _parents = <String, String>{};

  /// The build configurations of the native target named [target], in the
  /// file's order.
  List<Map<String, Object>> configurationsOf(String target) {
    final targets = [
      for (final object in objects.values)
        if (object['isa'] == 'PBXNativeTarget' && object['name'] == target)
          object,
    ];
    if (targets.length != 1) {
      throw StateError('Expected one $target target, found ${targets.length}.');
    }
    final list = objects[targets.single['buildConfigurationList']]!;
    return [
      for (final id in list['buildConfigurations']! as List) objects[id]!,
    ];
  }

  /// The path of the file or group [id], relative to the project's folder.
  String pathOf(String id) {
    final object = objects[id]!;
    final path = object['path'] as String? ?? '';
    final parent = _parents[id];
    return switch (object['sourceTree']) {
      '<group>' => p.posix.join(parent == null ? '' : pathOf(parent), path),
      'SOURCE_ROOT' => path,
      final tree => throw UnsupportedError('$id has source tree $tree.'),
    };
  }
}

/// A parser for the old-style property list that `project.pbxproj` is written
/// in: `{ key = value; }` dictionaries, `( value, )` lists, quoted and bare
/// strings, and `/* … */` and `// …` comments.
class _Plist {
  _Plist(this._text);

  final String _text;
  var _at = 0;

  Object parse() {
    final value = _value();
    _skipSpace();
    if (_at != _text.length) throw _error('the end of the file');
    return value;
  }

  Object _value() {
    if (_take('{')) {
      final dictionary = <String, Object>{};
      while (!_take('}')) {
        final key = _string();
        _expect('=');
        dictionary[key] = _value();
        _expect(';');
      }
      return dictionary;
    }
    if (_take('(')) {
      final list = <Object>[];
      while (!_take(')')) {
        list.add(_value());
        if (!_take(',')) {
          _expect(')');
          break;
        }
      }
      return list;
    }
    return _string();
  }

  String _string() {
    _skipSpace();
    if (_take('"')) {
      final string = StringBuffer();
      while (true) {
        if (_at >= _text.length) throw _error('a closing quote');
        final char = _text[_at++];
        if (char == '"') return string.toString();
        if (char != r'\') {
          string.write(char);
          continue;
        }
        if (_at >= _text.length) throw _error('an escaped character');
        final escaped = _text[_at++];
        string.write(switch (escaped) {
          'n' => '\n',
          't' => '\t',
          'r' => '\r',
          _ => escaped,
        });
      }
    }
    final start = _at;
    while (_at < _text.length && !_delimiters.contains(_text[_at])) {
      _at++;
    }
    if (_at == start) throw _error('a string');
    return _text.substring(start, _at);
  }

  static const _delimiters = ' \t\r\n{}();,="';

  void _skipSpace() {
    while (_at < _text.length) {
      if (' \t\r\n'.contains(_text[_at])) {
        _at++;
      } else if (_text.startsWith('/*', _at)) {
        final end = _text.indexOf('*/', _at + 2);
        if (end < 0) throw _error('the end of a comment');
        _at = end + 2;
      } else if (_text.startsWith('//', _at)) {
        final end = _text.indexOf('\n', _at);
        _at = end < 0 ? _text.length : end + 1;
      } else {
        return;
      }
    }
  }

  /// Skips space and comments, then consumes [token] if it comes next.
  bool _take(String token) {
    _skipSpace();
    if (!_text.startsWith(token, _at)) return false;
    _at += token.length;
    return true;
  }

  void _expect(String token) {
    if (!_take(token)) throw _error('"$token"');
  }

  FormatException _error(String expected) =>
      FormatException('Expected $expected in the property list.', _text, _at);
}
