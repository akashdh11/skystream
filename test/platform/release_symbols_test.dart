/// The symbols of the builds we hand out (scripts/pack_symbols.sh).
///
/// Every such build is made with `--split-debug-info`. It saves memory, and the
/// stack traces in a person's report are then addresses, which nobody can read
/// without the files the build wrote beside it. So no build may be handed out
/// without them, and a release keeps them.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import 'support/workflows.dart';

const _release = '.github/workflows/release.yml';
const _preview = '.github/workflows/preview.yml';
const _systems = ['android', 'ios', 'macos', 'windows', 'linux'];

/// The files that Flutter writes for all of a release's builds.
const _symbols = [
  'app.android-arm.symbols',
  'app.android-arm64.symbols',
  'app.android-x64.symbols',
  'app.ios-arm64.symbols',
  'app.darwin-arm64.symbols',
  'app.darwin-x86_64.symbols',
  'app.windows-x64.symbols',
  'app.linux-x64.symbols',
  'app.linux-arm64.symbols',
];

void main() {
  for (final path in [_release, _preview]) {
    test('${p.basename(path)} splits the symbols off every build it hands out, '
        'and hides no names', () {
      for (final system in _systems) {
        final builds = [
          for (final run in jobRuns(path, system))
            for (final line in run.split('\n'))
              if (line.contains('flutter build') &&
                      !line.contains(' --debug ') ||
                  line.contains('fastforge package'))
                line.trim(),
        ];
        expect(builds, isNotEmpty, reason: system);
        for (final build in builds) {
          expect(
            build,
            matches(RegExp(r'split-debug-info=("\$PWD/symbols"|symbols)[ ,]')),
            reason: system,
          );
          expect(build, isNot(contains('obfuscate')), reason: system);
        }
      }
    });

    test('${p.basename(path)} keeps the symbols of every job', () {
      final jobs =
          (loadYaml(File(path).readAsStringSync()) as YamlMap)['jobs']
              as YamlMap;
      for (final system in _systems) {
        final kept = [
          for (final step in (jobs[system] as YamlMap)['steps'] as YamlList)
            if ((step as YamlMap)['with'] case {'path': 'symbols/'}) step,
        ];
        expect(kept, hasLength(1), reason: system);
        final hand = kept.single['with'] as YamlMap;
        expect(hand['name'], contains('symbols'));
        expect(hand['if-no-files-found'], 'error', reason: system);
        // Without the processor the second build would take the first's place.
        final builds = (jobs[system] as YamlMap)['strategy'] != null;
        expect('${hand['name']}'.contains('matrix.arch'), builds);
      }
    });
  }

  group('the archive', () {
    late Directory scratch;
    late Directory from;
    late File archive;

    setUp(() {
      scratch = Directory.systemTemp.createTempSync('release_symbols_');
      addTearDown(() => scratch.deleteSync(recursive: true));
      from = Directory('${scratch.path}/symbols')..createSync();
      archive = File('${scratch.path}/skystream-symbols-v3.0.0.tar.xz');
    });

    void put(Iterable<String> names) {
      for (final name in names) {
        File('${from.path}/$name').writeAsStringSync(name);
      }
    }

    (int, String) pack([List<String> systems = _systems]) {
      final result = Process.runSync(
        'bash',
        ['scripts/pack_symbols.sh', 'v3.0.0', from.path, archive.path],
        // As the workflow writes them: a gap for each system left out.
        environment: {'SYSTEMS': ' ${systems.join('  ')}  '},
      );
      return (result.exitCode, '${result.stdout}${result.stderr}');
    }

    test("holds each build's file in a folder with the version", () {
      put(_symbols);
      final (code, output) = pack();
      expect(code, 0, reason: output);
      final listed = Process.runSync('tar', ['-tf', archive.path]);
      expect(
        [
          for (final line in '${listed.stdout}'.trim().split('\n'))
            if (!line.endsWith('/')) line,
        ],
        unorderedEquals([
          for (final name in _symbols) 'skystream-symbols-v3.0.0/$name',
        ]),
      );
    });

    test('is not made when a file is missing, empty or of no build', () {
      put(_symbols.skip(1));
      File('${from.path}/${_symbols[1]}').writeAsStringSync('');
      put(['app.linux-riscv64.symbols']);
      final (code, output) = pack();
      expect(code, isNot(0));
      expect(
        output,
        allOf(
          contains('${_symbols[0]} is missing or empty'),
          contains('${_symbols[1]} is missing or empty'),
          contains('app.linux-riscv64.symbols belongs to no build'),
        ),
      );
      expect(archive.existsSync(), isFalse);
    });

    test('holds the systems that were built, and there has to be one', () {
      put(['app.ios-arm64.symbols']);
      expect(pack(['ios']).$1, 0);
      expect(archive.existsSync(), isTrue);
      expect(pack([]).$1, isNot(0));
    });
  }, skip: Platform.isWindows ? 'the script runs on Linux and macOS' : null);
}
