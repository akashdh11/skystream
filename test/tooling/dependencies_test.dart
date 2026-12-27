import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

const _removed = [
  'dpad',
  'dynamic_color',
  'expressive_loading_indicator',
  'visibility_detector',
  'flutter_hooks',
  'hooks_riverpod',
  'qr_flutter',
  'shimmer',
];

void main() {
  final pubspec = loadYaml(File('pubspec.yaml').readAsStringSync()) as YamlMap;
  final deps = pubspec['dependencies'] as YamlMap;
  final devDeps = pubspec['dev_dependencies'] as YamlMap;
  test('the packages only v2 UI used are gone', () {
    for (final p in _removed) {
      expect(deps.containsKey(p), isFalse, reason: p);
      expect(devDeps.containsKey(p), isFalse, reason: p);
    }
  });
  // They came from fonts.gstatic.com on first launch: a TV box without a network
  // drew the whole app in a fallback font. The app's font is in the bundle.
  test('nothing fetches a font at runtime', () {
    expect(deps.containsKey('google_fonts'), isFalse);
    final lib = Directory('lib').listSync(recursive: true).whereType<File>();
    final sources = lib.where((file) => file.path.endsWith('.dart'));
    expect(sources, isNotEmpty);
    expect([
      for (final file in sources)
        if (file.readAsStringSync().contains(
          RegExp(r'package:google_fonts|GoogleFonts\.'),
        ))
          file.path,
    ], isEmpty);
  });
  test('talker_flutter serves the tests only', () {
    expect(deps.containsKey('talker_flutter'), isFalse);
    expect(devDeps.containsKey('talker_flutter'), isTrue);
  });
}
