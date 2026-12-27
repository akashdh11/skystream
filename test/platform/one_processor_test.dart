/// Each Mac image is for one processor (scripts/one_processor.sh).
///
/// The player's ready-made frameworks come with the code of both. Left as they
/// are, every person loads 23 MB that their Mac can't run.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import 'support/workflows.dart';

const _script = 'scripts/one_processor.sh';

void main() {
  for (final path in [
    '.github/workflows/release.yml',
    '.github/workflows/preview.yml',
  ]) {
    test(
      '${p.basename(path)} takes the other processor out after the build and '
      'before the app is signed, and packs the image tightly',
      () {
        final all = jobRuns(path, 'macos').join('\n');
        final build = all.indexOf('xcodebuild -workspace');
        final thin = all.indexOf('$_script "');
        final sign = all.indexOf('codesign --force');
        expect(build, isNonNegative);
        expect(thin, greaterThan(build));
        expect(sign, greaterThan(thin));
        expect(
          all.substring(thin).split('\n').first,
          endsWith(r'"${{ matrix.xcode_arch }}"'),
        );
        expect(all, contains('-format ULMO'));
        expect(all, isNot(contains('UDZO')));
      },
    );
  }

  test('no setting of a person or of a later Flutter leaves Intel out', () {
    final flutter =
        (loadYaml(File('pubspec.yaml').readAsStringSync())
                as YamlMap)['flutter']
            as YamlMap;
    expect(flutter['config'], containsPair('enable-macos-arm64-only', false));
  });

  group('the script', () {
    late Directory scratch;
    late Directory app;

    /// Stands in for Apple's `lipo`, so that this runs on every system: a
    /// program is a text that begins with the processors it is for.
    setUp(() {
      scratch = Directory.systemTemp.createTempSync('one_processor');
      addTearDown(() => scratch.deleteSync(recursive: true));
      File('${scratch.path}/bin/lipo')
        ..createSync(recursive: true)
        ..writeAsStringSync(r'''
#!/usr/bin/env bash
case $1 in
  -archs) head -1 "$2" | grep '^for: ' | cut -c 6- | grep . ;;
  -thin) [ "$4" = -output ] && { echo "for: $2"; sed 1d "$3"; } > "$5" ;;
esac
''');
      Process.runSync('chmod', ['+x', '${scratch.path}/bin/lipo']);
      app = Directory('${scratch.path}/Sky Stream.app')..createSync();
    });

    File put(String path, String text) => File('${app.path}/$path')
      ..createSync(recursive: true)
      ..writeAsStringSync(text);

    ProcessResult run(String arch) => Process.runSync(
      'bash',
      [_script, app.path, arch],
      environment: {
        'PATH': '${scratch.path}/bin:${Platform.environment['PATH']}',
      },
    );

    test('leaves one processor in every program, and all else as it is', () {
      final player = put(
        'Frameworks/Player.framework/Versions/A/Player',
        'for: x86_64 arm64\nplays',
      );
      Process.runSync('chmod', ['+x', player.path]);
      final link = Link('${app.path}/Frameworks/Player.framework/Player')
        ..createSync('Versions/A/Player');
      final own = put('MacOS/Sky Stream', 'for: arm64\nstarts');
      final picture = put('Resources/a picture.png', 'no program');

      final result = run('arm64');

      expect(result.exitCode, 0, reason: '${result.stdout}${result.stderr}');
      expect(player.readAsStringSync(), 'for: arm64\nplays');
      expect(player.statSync().modeString(), contains('x'));
      expect(link.targetSync(), 'Versions/A/Player');
      expect(own.readAsStringSync(), 'for: arm64\nstarts');
      expect(picture.readAsStringSync(), 'no program');
      expect(
        app.listSync(recursive: true, followLinks: false).whereType<File>(),
        hasLength(3),
      );
    });

    test('stops at a program that this processor cannot run', () {
      put('MacOS/Sky Stream', 'for: x86_64\nstarts');
      put('Resources/TorrServer-darwin-arm64', 'for: arm64\nserves');

      final result = run('x86_64');

      expect(result.exitCode, isNot(0));
      expect(
        '${result.stdout}',
        contains('Resources/TorrServer-darwin-arm64 is for arm64 alone'),
      );
    });

    test('stops where it finds no program at all', () {
      put('Resources/a picture.png', 'no program');

      final result = run('arm64');

      expect(result.exitCode, isNot(0));
      expect('${result.stdout}', contains('there is no program in'));
    });
  }, skip: Platform.isWindows ? 'bash' : false);
}
