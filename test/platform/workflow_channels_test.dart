/// The channel each workflow builds, pinned.
///
/// A build that names no channel quietly takes the production identity, and a
/// release that builds the preview identity ships it. So the workflows name the
/// channel of every build, and the release workflow's file names follow the
/// build's. Each group reads the three workflows' builds for one platform.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import '../../tool/src/workspace.dart';
import 'support/workflows.dart';

void main() {
  group('android', () {
    test('release builds every APK from the production flavor', () {
      final runs = jobRuns(
        '.github/workflows/release.yml',
        'android',
      ).where((r) => r.contains('flutter build apk'));
      expect(runs, hasLength(3));
      for (final r in runs) {
        expect(r, contains('--flavor production'));
      }
    });
    test('the release renames the flavored APK names', () {
      final rename = jobRuns(
        '.github/workflows/release.yml',
        'android',
      ).firstWhere((r) => r.contains('skystream-android-universal'));

      // The runner's working directory after the three builds. For an app,
      // Flutter names a split APK app-<abi>-<flavor>-<mode>.apk and any other
      // app-<flavor>-<mode>.apk (flutter_tools: FlutterPlugin.kt and gradle.dart
      // `listApkPaths`; the split names were checked against a real
      // `flutter build apk --release --split-per-abi --flavor production`).
      const abis = ['arm64-v8a', 'armeabi-v7a', 'x86_64'];
      final apks = [
        'app-production-release.apk',
        'app-production-debug.apk',
        for (final abi in abis) 'app-$abi-production-release.apk',
      ];
      final scratch = Directory.systemTemp.createTempSync('release_rename_');
      addTearDown(() => scratch.deleteSync(recursive: true));

      // GitHub puts the version in before the shell sees the script, and runs
      // it with `bash -e`. A loop whose glob matches nothing does nothing and
      // still exits 0, so the checks below are on the assets that come out.
      final script = rename.replaceAll(
        RegExp(r'\$\{\{\s*needs\.version\.outputs\.version\s*\}\}'),
        'v9.9.9',
      );
      var runs = 0;
      // Runs the step in a fresh runner folder where the builds wrote names.
      (Directory, Directory, ProcessResult) renameBuilt(List<String> names) {
        final runner = Directory('${scratch.path}/runner${runs++}')
          ..createSync();
        final built = Directory('${runner.path}/build/app/outputs/flutter-apk')
          ..createSync(recursive: true);
        for (final name in names) {
          File('${built.path}/$name').createSync();
        }
        final result = Process.runSync('bash', [
          '-e',
          '-c',
          script,
        ], workingDirectory: runner.path);
        return (runner, built, result);
      }

      final (runner, built, result) = renameBuilt(apks);
      expect(result.exitCode, 0, reason: '${result.stderr}');
      expect(
        runner.listSync().whereType<File>().map((f) => p.basename(f.path)),
        unorderedEquals([
          'skystream-android-universal-v9.9.9.apk',
          'skystream-android-debug-v9.9.9.apk',
          for (final abi in abis) 'skystream-android-$abi-v9.9.9.apk',
        ]),
      );
      expect(
        built.listSync(),
        isEmpty,
        reason: 'every APK the builds wrote is renamed',
      );

      // A build that wrote one APK fewer, or a rename that missed one, would
      // publish a release without it.
      for (final missing in apks) {
        final (_, _, result) = renameBuilt([...apks]..remove(missing));
        expect(
          result.exitCode,
          isNot(0),
          reason: 'the step passes without $missing',
        );
      }
    });
    test(
      'preview builds the preview flavor',
      () => expect(
        jobRuns(
          '.github/workflows/preview.yml',
          'android',
        ).firstWhere((r) => r.contains('flutter build apk')),
        contains('--flavor preview'),
      ),
    );
    test('CI builds and smoke-tests the preview flavor', () {
      expect(
        matrixPicker('.github/workflows/ci.yml'),
        contains('flutter build apk --debug --flavor preview'),
      );
      // Scoped to the emulator script, the run that takes its tests straight
      // from `find`, because the iOS simulator run names the flavor too.
      expect(
        jobRuns('.github/workflows/ci.yml', 'smoke-mobile').join('\n'),
        contains(
          r'flutter test --no-pub --flavor preview '
          r'--dart-define=SKYSTREAM_CHANNEL=preview $(find integration_test',
        ),
      );
    });
  });

  group('apple', () {
    test(
      'release builds iOS from the production flavor',
      () => expect(
        _line(jobRuns(_release, 'ios'), 'flutter build ios'),
        contains('--flavor production'),
      ),
    );
    test('release builds the macOS production scheme', () {
      final runs = jobRuns(_release, 'macos');
      expect(
        _line(runs, 'flutter build macos'),
        contains('--flavor production'),
      );
      expect(
        runs.join('\n'),
        allOf(
          contains('-scheme production'),
          contains('-configuration Release-production'),
        ),
      );
      expect(
        _appPath(runs),
        'build/macos/Build/Products/Release-production/SkyStream.app',
      );
      _expectPackages(runs, 'Release-production', 'SkyStream', zip: false);
    });
    test('preview builds the Apple preview flavor', () {
      expect(
        _line(jobRuns(_preview, 'ios'), 'flutter build ios'),
        contains('--flavor preview'),
      );
      final runs = jobRuns(_preview, 'macos');
      expect(_line(runs, 'flutter build macos'), contains('--flavor preview'));
      expect(
        runs.join('\n'),
        allOf(
          contains('-scheme preview'),
          contains('-configuration Release-preview'),
        ),
      );
      expect(
        _appPath(runs),
        'build/macos/Build/Products/Release-preview/SkyStream Preview.app',
      );
      _expectPackages(runs, 'Release-preview', 'SkyStream Preview');
    });
    test('CI builds Apple targets with the preview flavor', () {
      expect(
        matrixEntry(_ci, 'IOS')['build'],
        contains('flutter build ios --debug --no-codesign --flavor preview'),
      );
      final macos = matrixEntry(_ci, 'MACOS');
      expect(
        macos['build'],
        contains('flutter build macos --debug --flavor preview'),
      );
      expect(macos['out'], 'build/macos/Build/Products/Debug-preview');
      final x64 = matrixEntry(_ci, 'MACOS_X64');
      expect(
        x64['build'],
        allOf(
          contains(
            'flutter build macos --debug --config-only --flavor preview',
          ),
          contains('-configuration Debug-preview -scheme preview'),
        ),
      );
      expect(x64['out'], 'build/macos/Build/Products/Debug-preview');
    });
    test('CI smoke-tests Apple targets with the preview flavor', () {
      expect(
        jobRuns(_ci, 'smoke-mobile').join('\n'),
        contains(r'tool/ios_smoke.sh "$SIM_UDID" "${TESTS[@]}"'),
      );
      expect(
        File('tool/ios_smoke.sh').readAsStringSync(),
        contains(
          r'flutter test --no-pub --flavor preview '
          r'--dart-define=SKYSTREAM_CHANNEL=preview "$1" -d "$simulator"',
        ),
      );

      // The desktop smoke step is one script for macOS, Windows and Linux, and
      // only the Xcode project has flavors. Run it for each with a `flutter`
      // that records its arguments.
      final smoke = jobRuns(
        _ci,
        'build',
      ).singleWhere((r) => r.contains(r'-d "$DEVICE"'));
      final scratch = Directory.systemTemp.createTempSync('desktop_smoke_');
      addTearDown(() => scratch.deleteSync(recursive: true));
      File('${scratch.path}/integration_test/app_smoke_test.dart')
          .createSync(recursive: true);
      final bin = Directory('${scratch.path}/bin')..createSync();
      File('${bin.path}/flutter')
          .writeAsStringSync('#!/bin/sh\necho "\$*" >> "\$FLUTTER_CALLS"\n');
      Process.runSync('chmod', ['+x', '${bin.path}/flutter']);
      String flutterCalls(String device) {
        final calls = File('${scratch.path}/$device.calls');
        final result = Process.runSync(
          'bash',
          ['-e', '-c', smoke],
          workingDirectory: scratch.path,
          environment: {
            'DEVICE': device,
            'FLUTTER_CALLS': calls.path,
            'PATH': '${bin.path}:${Platform.environment['PATH']}',
          },
        );
        expect(result.exitCode, 0, reason: '${result.stderr}');
        return calls.readAsStringSync();
      }

      expect(
        flutterCalls('macos'),
        allOf(contains('test --no-pub'), contains('--flavor preview')),
      );
      for (final device in ['windows', 'linux']) {
        expect(
          flutterCalls(device),
          allOf(contains('test --no-pub'), isNot(contains('--flavor'))),
          reason: device,
        );
      }
    });
  });

  // The channel define: Windows and Linux take their identity from it, and
  // every platform's AppChannel reads it first.
  group('channel', () {
    test('every preview build is preview', () {
      final defines = _defineFiles(_preview);
      expect(defines, hasLength(5));
      for (final d in defines) {
        expect(d['SKYSTREAM_CHANNEL'], 'preview');
      }
      expect(
        _line(jobRuns(_preview, 'windows'), 'ISCC.exe'),
        contains('/DChannel=preview'),
      );
      expect(
        _line(jobRuns(_preview, 'linux'), 'build_appimage.sh'),
        contains(
          'APP_ID=dev.akash.skystream.preview ./scripts/build_appimage.sh',
        ),
      );
    });
    test('every release build is production', () {
      final defines = _defineFiles(_release);
      expect(defines, hasLength(5));
      for (final d in defines) {
        expect(d['SKYSTREAM_CHANNEL'], 'production');
      }
      expect(
        File(_release).readAsLinesSync().where(
          (line) =>
              !line.trimLeft().startsWith('#') &&
              line.toLowerCase().contains('preview'),
        ),
        isEmpty,
      );
    });
    test('CI builds and smoke-tests the preview channel', () {
      const define = '--dart-define=SKYSTREAM_CHANNEL=preview';
      final entries = [
        for (final m in RegExp(
          r"^\s*([A-Z][A-Z0-9_]*)='\{",
          multiLine: true,
        ).allMatches(matrixPicker(_ci)))
          m[1]!,
      ];
      expect(
        entries,
        containsAll([
          'ANDROID',
          'LINUX',
          'LINUX_ARM64',
          'WINDOWS',
          'MACOS',
          'MACOS_X64',
          'IOS',
        ]),
      );
      for (final name in entries) {
        // The define goes to `flutter build`, not to a command chained after it.
        expect(
          matrixEntry(_ci, name)['build'],
          matches(RegExp('flutter build [^&]*${RegExp.escape(define)}')),
          reason: name,
        );
      }

      // The runs that start the app on a device; `flutter test test/…` runs on
      // the host.
      final runs = [
        for (final job in ['build', 'build-linux', 'smoke-mobile'])
          ...jobRuns(_ci, job),
        File('tool/ios_smoke.sh').readAsStringSync(),
      ];
      final smoke = [
        for (final line in runs.expand((r) => r.split('\n')))
          if (line.contains('flutter test') &&
              !line.contains('flutter test test/'))
            line,
      ];
      expect(smoke, hasLength(4));
      for (final line in smoke) {
        expect(line, contains(define));
      }
    });
  });

  group('ci', () {
    test('the Linux gate runs all of tool/check.sh, its tests in parts, and '
        'the Riverpod plugin after its analysis', () {
      final runs = jobRuns(_ci, 'analyze');
      final check = runs.indexWhere((r) => r.trim() == 'tool/check.sh code');
      expect(check, isNonNegative);
      expect(
        runs.indexWhere((r) => r.contains('dart analyze --fatal-infos')),
        greaterThan(check),
      );
      expect(
        runs.where(
          (r) => r.trim() == 'flutter analyze' || r.trim() == 'flutter test',
        ),
        isEmpty,
      );
      expect(
        jobRuns(_ci, 'test').last,
        contains(r'tool/check.sh ${{ matrix.part }}'),
      );
      final job = (_workflow(_ci)['jobs'] as YamlMap)['test'] as YamlMap;
      final matrix = (job['strategy'] as YamlMap)['matrix'] as YamlMap;
      final parts = (matrix['part'] as YamlList).cast<String>();
      // Each part of the app's tests and of the packages', once: a part that is
      // missing here is a set of tests that nobody runs.
      for (final what in ['app', 'packages']) {
        final own = parts.where((part) => part.startsWith('$what ')).toList();
        expect(own, [
          for (var k = 1; k <= own.length; k++) '$what $k/${own.length}',
        ]);
        expect(own, isNotEmpty);
      }
      expect(
        parts.where((part) => !part.contains(RegExp('^(app|packages) '))),
        isEmpty,
      );
    });
    // As tool/android_tests.sh does for the player's. [reds] are the files with
    // a red test, one list a run.
    test('tool/check.sh gives a few red files a second try by themselves, and '
        'nothing else', () {
      final script = File('tool/check.sh').readAsStringSync();
      final from = script.indexOf('two_tries() {');
      final function = script.substring(
        from,
        script.indexOf('\n}\n', from) + 3,
      );
      List<Object> run(List<List<String>> reds, {bool breaks = false}) {
        final folder = Directory.systemTemp.createTempSync('two_tries');
        addTearDown(() => folder.deleteSync(recursive: true));
        for (final (i, files) in reds.indexed) {
          final names = {'good_test.dart', ...files}.toList();
          File('${folder.path}/run-${i + 1}').writeAsStringSync(
            [
              for (final (id, name) in names.indexed) ...[
                {
                  'type': 'suite',
                  'suite': {'id': id, 'path': name},
                },
                {
                  'type': 'testStart',
                  'test': {'id': id + 100, 'suiteID': id},
                },
                {
                  'type': 'testDone',
                  'testID': id + 100,
                  'result': files.contains(name) ? 'failure' : 'success',
                },
              ],
            ].map((event) => '${jsonEncode(event)}\n').join(),
          );
        }
        File('${folder.path}/runner').writeAsStringSync("""
#!/usr/bin/env bash
said="\$*"
echo "\${said%% --file-reporter*}" >> calls
n=\$(wc -l < calls | tr -d ' ')
${breaks ? 'exit 1' : ''}
if [[ "\$said" == *json:* ]]; then cat "run-\$n" > "\${said##*json:}"; fi
! grep -q failure "run-\$n"
""");
        final result = Process.runSync('bash', [
          '-c',
          'set -euo pipefail\nroot="${Directory.current.path}"\n$function\n'
              'two_tries bash runner all\necho through',
        ], workingDirectory: folder.path);
        expect(
          '${result.stdout}'.contains('through'),
          result.exitCode == 0,
          reason: '${result.stderr}',
        );
        return [
          result.exitCode,
          ...File('${folder.path}/calls').readAsLinesSync(),
        ];
      }

      const again = '-j 1 a_test.dart b_test.dart';
      const late = ['a_test.dart', 'b_test.dart'];
      expect(run([[]]), [0, 'all']);
      expect(run([late, []]), [0, 'all', again]);
      expect(
        run([
          late,
          ['b_test.dart'],
        ]),
        [1, 'all', again],
      );
      // Too many for bad luck, and a run that breaks before its first test.
      expect(
        run([
          [for (var i = 0; i < 6; i++) '${i}_test.dart'],
        ]),
        [1, 'all'],
      );
      expect(run([], breaks: true), [1, 'all']);
    }, skip: Platform.isWindows ? 'needs bash' : null);
    test('tool/check.sh runs every package, and names the red ones', () {
      final script = File('tool/check.sh').readAsStringSync();
      List<String> run(String red) {
        final folder = Directory.systemTemp.createTempSync('red_packages');
        addTearDown(() => folder.deleteSync(recursive: true));
        for (final package in ['sky_core', 'sky_net', 'sky_data']) {
          File('${folder.path}/packages/$package/test/a_test.dart')
            ..createSync(recursive: true)
            ..writeAsStringSync("@Tags(['alone'])\n");
          File('${folder.path}/packages/$package/pubspec.yaml').createSync();
        }
        final result = Process.runSync('bash', [
          '-c',
          """
set -euo pipefail
part=1/1
wants() { [ "\$1" = packages ]; }
of_part() { cat; }
two_tries() { echo "\${PWD##*/} \$*" >> ../../calls; [ "\${PWD##*/}" != "$red" ] || [ "\$3" = -j ]; }
${script.substring(script.indexOf('run_tests() {'))}
""",
        ], workingDirectory: folder.path);
        return [
          '${result.exitCode}',
          ...'${result.stderr}'.trim().split('\n'),
          ...File('${folder.path}/calls').readAsLinesSync(),
        ];
      }

      final calls = [
        for (final package in ['sky_core', 'sky_net', 'sky_data']) ...[
          '$package dart test --exclude-tags alone',
          '$package dart test -j 1 test/a_test.dart',
        ],
      ];
      expect(run('none'), ['0', '', ...calls]);
      // Red before its `alone` files, which pass: red all the same.
      expect(run('sky_net'), ['1', 'Red packages: sky_net', ...calls]);
    }, skip: Platform.isWindows ? 'needs bash' : null);
    test('tool/check.sh takes a part of its tests, and nothing else', () {
      for (final words in [
        ['tests'],
        ['app', '0/6'],
        ['app', '7/6'],
        ['app', '3'],
        ['packages', '1/2/3'],
      ]) {
        final run = Process.runSync('bash', ['tool/check.sh', ...words]);
        expect(run.exitCode, 2, reason: '$words');
      }
    }, skip: Platform.isWindows ? 'no bash' : null);
    // path_provider falls back to production's folders, named for the binary,
    // when the application ID's own don't exist. The Linux smoke run makes them
    // first, so integration_test/app_channel_test.dart shows a preview build
    // passing them by.
    test('the Linux smoke run makes the legacy folders first', () {
      final smoke = jobRuns(
        _ci,
        'build-linux',
      ).singleWhere((r) => r.contains('-d linux'));
      final scratch = Directory.systemTemp.createTempSync('linux_smoke_');
      addTearDown(() => scratch.deleteSync(recursive: true));
      File('${scratch.path}/integration_test/app_channel_test.dart')
          .createSync(recursive: true);
      final home = Directory('${scratch.path}/home')..createSync();
      final bin = Directory('${scratch.path}/bin')..createSync();
      // xvfb-run runs its command; flutter notes whether both folders are there.
      File('${bin.path}/xvfb-run')
          .writeAsStringSync('#!/bin/sh\nshift\nexec "\$@"\n');
      File('${bin.path}/flutter').writeAsStringSync(
        '#!/bin/sh\n'
        r'[ -d "$HOME/.local/share/skystream" ] && [ -d "$HOME/.cache/skystream" ]'
        ' && echo both >> "\$HOME/calls"\nexit 0\n',
      );
      Process.runSync('chmod', [
        '+x',
        '${bin.path}/xvfb-run',
        '${bin.path}/flutter',
      ]);
      final result = Process.runSync(
        'bash',
        ['-e', '-c', smoke],
        workingDirectory: scratch.path,
        environment: {
          'HOME': home.path,
          'XDG_DATA_HOME': '',
          'XDG_CACHE_HOME': '',
          'PATH': '${bin.path}:${Platform.environment['PATH']}',
        },
      );
      expect(result.exitCode, 0, reason: '${result.stderr}');
      expect(File('${home.path}/calls').readAsStringSync(), 'both\n');
    });
    // The kept packages and the player's engines hold the native code. The
    // workspace members are Dart, and a native plugin they add changes
    // pubspec.lock.
    test('a pull request builds every platform only for a native change', () {
      for (final package in [...kKeptPackages, ...kPlayerEnginePackages]) {
        expect(
          _pullRequestMatrix('packages/$package/x.cpp'),
          _everyPlatform,
          reason: package,
        );
      }
      for (final member in kWorkspacePackages) {
        expect(_pullRequestMatrix('packages/$member/lib/x.dart'), [
          'Android',
        ], reason: member);
      }
      expect(_pullRequestMatrix('pubspec.lock'), _everyPlatform);
      expect(_pullRequestMatrix('lib/main.dart'), ['Android']);
    });
    // A pipe holds 64 KiB, so a `grep -q` that quits at the first line would
    // leave most of this list unwritten, and under pipefail the writer's
    // SIGPIPE would make the native change look like a Dart-only one.
    test('a native change still builds every platform in a list longer than '
        'a pipe holds', () {
      final changed = [
        'packages/flutter_js_ng/x.cpp',
        for (var i = 0; i < 5000; i++)
          'lib/f${'$i'.padLeft(5, '0')}/some/long/path/name/file.dart',
      ].join('\n');
      expect(changed.length, greaterThan(200 * 1024));
      expect(_pullRequestMatrix(changed), _everyPlatform);
    });
    // `yes` never ends by itself: it is cut off when its reader is through, and
    // under pipefail that fails the step whose command went well.
    test('no step pipes `yes` into a command under pipefail', () {
      final yes = RegExp(r'\byes\b[^|\n]*\|(?!\|)');
      for (final file in Directory('.github/workflows').listSync()) {
        final jobs =
            (loadYaml(File(file.path).readAsStringSync()) as YamlMap)['jobs']
                as YamlMap;
        for (final job in jobs.keys.cast<String>()) {
          for (final run in jobRuns(file.path, job)) {
            if (!run.contains('pipefail')) continue;
            expect(yes.hasMatch(run), isFalse, reason: '${file.path}: $job');
          }
        }
      }
    });
    // What needs more than the app runs on request: a fresh install, servers or
    // files of its own, `flutter drive`, a real screen, a person or the network.
    // The smoke runs once named what they leave out, and five folders came in
    // unseen as they were written, most of whose suites can't pass there.
    test(
      'the smoke runs name the suites they take, each of which needs nothing '
      'but the app',
      () {
        final list = RegExp(
          r"find (integration_test/.*?) -name '\*_test\.dart'",
        );
        final taken = [
          for (final line in File('.github/workflows/ci.yml').readAsLinesSync())
            if (line.contains('find integration_test'))
              list.firstMatch(line)?.group(1),
        ];
        expect(taken, hasLength(4));
        expect(taken.toSet(), {
          'integration_test/app_*_test.dart integration_test/compat '
              'integration_test/extensions integration_test/metadata',
        });
        final suites = [
          for (final file in Directory(
            'integration_test',
          ).listSync(recursive: true).whereType<File>())
            if (RegExp(
              r'^integration_test/(app_[a-z_]+|(compat|extensions|metadata)/.+)'
              r'_test\.dart$',
            ).hasMatch(p.posix.joinAll(p.split(file.path))))
              p.posix.joinAll(p.split(file.path)),
        ]..sort();
        expect(suites, [
          'integration_test/app_channel_test.dart',
          'integration_test/app_smoke_test.dart',
          'integration_test/compat/compat_test.dart',
          'integration_test/extensions/js_pool_test.dart',
          'integration_test/extensions/quickjs_apple_smoke_test.dart',
          'integration_test/metadata/metadata_clients_test.dart',
        ]);
      },
    );
    // A case's own `skip: false` counts for more than its group's reason, and
    // runs the case where the group skips.
    test("the compatibility suite's cases skip with their group", () {
      final cases = File('integration_test/compat/compat_test.dart')
          .readAsLinesSync()
          .where((l) => l.startsWith('      skip: '));
      for (final line in cases) {
        expect(line, endsWith('? true : null,'));
      }
    });
    // No gate ran the Android JVM unit tests (the phase-final carry). The
    // Android leg runs them after its debug build, which writes the Gradle
    // wrapper they run with, and keeps their report when they fail.
    test('the Android leg runs the JVM unit tests after its build, and keeps '
        'their reports when they fail', () {
      final steps = _steps(_ci, 'build');
      int indexOf(bool Function(YamlMap step) test) => steps.indexWhere(test);
      final build = indexOf((s) => s['run'] == r'${{ matrix.build }}');
      final unit = indexOf((s) => s['name'] == 'Android Unit Tests');
      expect(build, isNonNegative);
      expect(unit, greaterThan(build));
      expect(
        {
          for (final key in ['if', 'run']) key: '${steps[unit][key]}'.trim(),
        },
        {'if': "matrix.name == 'Android'", 'run': 'tool/android_tests.sh'},
      );
      final report = indexOf(
        (s) =>
            '${s['uses']}'.startsWith('actions/upload-artifact@') &&
            '${(s['with'] as YamlMap?)?['path']}'.trim() ==
                'build/app/reports/tests/testPreviewDebugUnitTest\n'
                    'build/device_levels/reports/tests/testDebugUnitTest\n'
                    'build/sky_player_android/reports/tests/testDebugUnitTest',
      );
      expect(report, greaterThan(unit));
      expect(steps[report]['if'], "failure() && matrix.name == 'Android'");
    });
    // The player's tests hold a fast clock against a real one, and GitHub's
    // machines are slow: see the script's head. [reds] are the files with a red
    // test, one list a run of the player's.
    test("tool/android_tests.sh gives a few of the player's files a second try "
        'by themselves, and nothing else', () {
      List<Object> run(
        List<List<String>> reds, {
        bool appIsRed = false,
        bool breaks = false,
      }) {
        final root = Directory.systemTemp.createTempSync('android_tests');
        addTearDown(() => root.deleteSync(recursive: true));
        for (final folder in ['tool', 'android']) {
          Directory('${root.path}/$folder').createSync();
        }
        File('tool/android_tests.sh')
            .copySync('${root.path}/tool/android_tests.sh');
        for (final (i, files) in reds.indexed) {
          File('${root.path}/reds-${i + 1}')
              .writeAsStringSync([for (final file in files) '$file\n'].join());
        }
        File('${root.path}/android/gradlew').writeAsStringSync('''
#!/usr/bin/env bash
echo "\$*" >> ../calls
case "\$1" in :app:*) exit ${appIsRed ? 1 : 0};; esac
${breaks ? 'exit 1' : ''}
n=\$(grep -c '^:sky_player_android' ../calls)
out=../build/sky_player_android/test-results/testDebugUnitTest
mkdir -p "\$out"; rm -f "\$out"/*
echo '<testsuite><testcase/></testsuite>' > "\$out/TEST-a.GoodTest.xml"
while read -r name; do
  echo '<testsuite><testcase><failure/></testcase></testsuite>' > "\$out/TEST-\$name.xml"
done < "../reds-\$n"
[ ! -s "../reds-\$n" ]
''');
        Process.runSync('chmod', ['+x', '${root.path}/android/gradlew']);
        final result = Process.runSync('bash', [
          '${root.path}/tool/android_tests.sh',
        ]);
        final calls = File('${root.path}/calls').readAsLinesSync();
        return [
          result.exitCode,
          for (final call in calls)
            if (call.startsWith(':sky')) call,
        ];
      }

      const all = ':sky_player_android:testDebugUnitTest --console=plain';
      const again =
          ':sky_player_android:testDebugUnitTest --tests a.LateTest '
          '--tests b.LateTest --console=plain';
      const late = ['a.LateTest', 'b.LateTest'];
      expect(run([[]]), [0, all]);
      expect(run([late, []]), [0, all, again]);
      expect(
        run([
          late,
          ['b.LateTest'],
        ]),
        [1, all, again],
      );
      // Too many for bad luck, a build that breaks, and the app's own tests.
      expect(
        run([
          [for (var i = 0; i < 6; i++) 'a.Test$i'],
        ]),
        [1, all],
      );
      expect(run([], breaks: true), [1, all]);
      expect(run([], appIsRed: true), [1]);
    }, skip: Platform.isWindows ? 'needs bash' : null);
    // Flutter's tool may never hear of an app that it has started there: see the
    // script's head. [plan] is what each start of a suite comes to.
    test('tool/ios_smoke.sh starts a suite that hangs again, and no other', () {
      List<Object> run(List<String> plan) {
        final root = Directory.systemTemp.createTempSync('ios_smoke');
        addTearDown(() => root.deleteSync(recursive: true));
        Directory('${root.path}/tool').createSync();
        File('tool/ios_smoke.sh').copySync('${root.path}/tool/ios_smoke.sh');
        File('${root.path}/plan').writeAsStringSync('${plan.join('\n')}\n');
        const programs = {
          'flutter': r'''
echo "$6" >> calls
does=$(sed -n "$(grep -c _test calls)p" plan)
case "$does" in
  slow) sleep 4 ;;
  stuck) exec sleep 60 ;;
esac
echo 'Xcode build done.   1.0s'
case "$does" in
  hangs) exec sleep 60 ;;
  red) exit 1 ;;
esac
''',
          'xcrun': r'echo "$2 $3" >> calls',
        };
        for (final MapEntry(key: name, value: does) in programs.entries) {
          File('${root.path}/bin/$name')
            ..createSync(recursive: true)
            ..writeAsStringSync('#!/usr/bin/env bash\n$does\n');
          Process.runSync('chmod', ['+x', '${root.path}/bin/$name']);
        }
        final result = Process.runSync(
          'bash',
          ['${root.path}/tool/ios_smoke.sh', 'SIM', 'a_test', 'b_test'],
          environment: {
            'PATH': '${root.path}/bin:${Platform.environment['PATH']}',
            'SMOKE_SILENCE_S': '2',
          },
        );
        return [
          result.exitCode,
          ...File('${root.path}/calls').readAsLinesSync(),
        ];
      }

      const again = ['shutdown SIM', 'boot SIM', 'bootstatus SIM'];
      // A build says nothing for minutes, too, but not for ever.
      expect(run(['slow', 'hangs', 'green']), [
        0,
        ...['a_test', 'b_test', ...again, 'b_test'],
      ]);
      expect(run(['red', 'green']), [1, 'a_test', 'b_test']);
      // The computer is at fault then: the rest would only hang as well.
      expect(run(['hangs', 'stuck']), [
        1,
        ...['a_test', ...again, 'a_test'],
      ]);
    }, skip: Platform.isWindows ? 'needs bash' : null);
    // The package's own test of its Swift core skips off a Mac, and the check
    // job runs on Linux.
    test("the macOS leg runs the Swift tests of the player's engine after its "
        'build', () {
      final steps = _steps(_ci, 'build');
      int indexOf(bool Function(YamlMap step) test) => steps.indexWhere(test);
      final build = indexOf((s) => s['run'] == r'${{ matrix.build }}');
      final unit = indexOf((s) => s['run'] == 'swift test');
      expect(build, isNonNegative);
      expect(unit, greaterThan(build));
      expect(
        {
          for (final key in ['if', 'working-directory', 'env'])
            key: '${steps[unit][key]}',
        },
        {
          'if': "matrix.name == 'macOS'",
          'working-directory':
              'packages/sky_player_darwin/darwin/sky_player_darwin',
          'env': '{SKY_PLAYER_CORE_ONLY: 1}',
        },
      );
      expect(
        File('${steps[unit]['working-directory']}/Package.swift').existsSync(),
        isTrue,
      );
    });
  });

  // What draws the golden pictures and what compares them is one job, so that
  // it is one platform: ARM Linux, where `skipGoldens` lets their tests run
  // (packages/sky_test/lib/goldens.dart).
  group('goldens', () {
    late final ci = _workflow(_ci), workflow = _workflow(_kitGoldens);
    late final steps = _steps(_kitGoldens, 'goldens');
    YamlMap using(String action, String name) => steps.singleWhere(
      (s) => '${s['uses']}'.startsWith('$action@') && s['name'] == name,
    );

    // GitHub starts nothing of a ci.yml whose call the other workflow can't
    // take: with an input it does not declare, or fewer rights than it asks.
    test('CI calls the workflow that draws them, to compare them', () {
      final caller = (ci['jobs'] as YamlMap)['goldens'] as YamlMap;
      expect(caller['uses'], './$_kitGoldens');
      expect(caller['with'], {'compare': true});
      final on = workflow['on'] as YamlMap;
      final inputs = (on['workflow_call'] as YamlMap)['inputs'] as YamlMap;
      expect(inputs.keys, ['compare']);
      expect((inputs['compare'] as YamlMap)['type'], 'boolean');
      expect(workflow['permissions'], ci['permissions']);
      // `github.workflow` is the caller's in a call, so a group named by it
      // would cancel the very run that made the call.
      expect(workflow.keys, isNot(contains('concurrency')));
    });
    test('a call compares them, and a run by hand, which has no inputs, draws '
        'them', () {
      final on = workflow['on'] as YamlMap;
      expect(on.keys, ['workflow_dispatch', 'workflow_call']);
      expect(on['workflow_dispatch'], isNull);
      expect(
        {
          for (final s in steps)
            if ('${s['run']}'.startsWith('tool/goldens.sh')) s['run']: s['if'],
        },
        {
          'tool/goldens.sh --update-goldens': r'${{ !inputs.compare }}',
          'tool/goldens.sh': 'inputs.compare',
        },
      );
    });
    // flutter-action has no SDK to install there: Flutter's list of released
    // archives names none for ARM Linux.
    test('they run on ARM Linux, with a clone of Flutter at the pinned tag, '
        'which a cache keeps', () {
      final job = (workflow['jobs'] as YamlMap)['goldens'] as YamlMap;
      expect(job['runs-on'], 'ubuntu-26.04-arm');
      expect(
        steps.where((s) => '${s['uses']}'.contains('flutter-action')),
        isEmpty,
      );
      final cache = using('actions/cache', 'Cache Flutter');
      final cached = cache['with'] as YamlMap;
      expect(cached['path'], r'${{ runner.tool_cache }}/flutter');
      expect(
        cached['key'],
        allOf(
          contains(r'${{ runner.arch }}'),
          contains(r'${{ env.FLUTTER_VERSION }}'),
        ),
      );
      final clone = steps.singleWhere((s) => '${s['run']}'.contains('clone'));
      // Git refuses to clone into the folder the cache has filled.
      expect(clone['if'], "steps.${cache['id']}.outputs.cache-hit != 'true'");
      expect(
        clone['run'],
        allOf(
          contains(r'-b "$FLUTTER_VERSION"'),
          endsWith(r'"$RUNNER_TOOL_CACHE/flutter"'),
        ),
      );
    });
    test('the pictures drawn are uploaded, and the images of a comparison '
        'that failed', () {
      final drawn = using('actions/upload-artifact', 'Upload Goldens');
      final draw = steps.singleWhere((s) => s['name'] == 'Draw Goldens');
      expect(
        drawn['if'],
        "\${{ !cancelled() && steps.${draw['id']}.outcome != 'skipped' }}",
      );
      final failed = using('actions/upload-artifact', 'Upload Golden Failures');
      expect(failed['if'], r'${{ failure() && inputs.compare }}');
      expect((failed['with'] as YamlMap)['path'], '**/failures/*.png');
    });
    test('a pull request compares them when it touches what they are drawn '
        'from', () {
      for (final path in [
        'lib/main.dart',
        'lib/l10n/app_hi.arb',
        'assets/images/logo.png',
        'test/features/home/goldens/home_tv.png',
        'packages/device_levels/lib/device_levels.dart',
        for (final member in kWorkspacePackages) 'packages/$member/x.txt',
        'pubspec.lock',
        'dart_test.yaml',
        'tool/goldens.sh',
        _ci,
        _kitGoldens,
        'README.md\nlib/main.dart',
      ]) {
        expect(_picks(path)['goldens'], 'true', reason: path);
      }
      for (final path in [
        'README.md',
        'docs/CONTRIBUTING.md',
        'android/app/build.gradle.kts',
        'packages/flutter_js_ng/windows/plugin.cpp',
        'packages/sky_player_mpv/windows/plugin.cpp',
        'tool/check.sh',
        _release,
      ]) {
        expect(_picks(path)['goldens'], 'false', reason: path);
      }
    });
    test('a push and a run by hand always compare them', () {
      for (final event in ['push', 'workflow_dispatch']) {
        expect(_picks('README.md', event: event)['goldens'], 'true');
      }
    });
    // A tag can't tell ARM from x64, so on Linux `skipGoldens` alone decides.
    test("the kit's goldens skip by their tag on macOS and Windows", () {
      for (final f in ['dart_test.yaml', 'packages/nightfall/dart_test.yaml']) {
        final onOs =
            (_workflow(f)['tags'] as YamlMap)['nf-golden']['on_os'] as YamlMap;
        expect(onOs.keys.toSet(), {'mac-os', 'windows'}, reason: f);
      }
    });
  });

  // tool/codegen.dart runs build_runner with --workspace, so a workspace
  // member's generated code is written too, not only the app's.
  group('codegen', () {
    test('no workflow step calls build_runner itself: codegen goes through '
        'tool/codegen.dart or tool/check.sh', () {
      final workflows = [
        for (final f in Directory('.github/workflows').listSync())
          if (f is File && f.path.endsWith('.yml')) f.path,
      ]..sort();
      expect(workflows, containsAll([_ci, _preview, _release]));
      // A job that builds or starts the app, or draws its goldens, needs the
      // generated code first. The commands start their line: the `changes` job
      // only writes the matrix's build commands into JSON.
      final buildsTheApp = RegExp(
        r'^(xvfb-run -a )?(flutter build |flutter test --no-pub|'
        r'fastforge package|tool/goldens\.sh|\$\{\{ matrix\.build \}\})',
      );
      final building = <String>[];
      for (final workflow in workflows) {
        for (final job in _jobs(workflow)) {
          final lines = jobRuns(
            workflow,
            job,
          ).expand((r) => r.split('\n')).map((l) => l.trim()).toList();
          final where = '$workflow, job $job';
          expect(
            lines.where((l) => l.contains('build_runner')),
            isEmpty,
            reason: '$where: run dart run tool/codegen.dart instead',
          );
          final build = lines.indexWhere(buildsTheApp.hasMatch);
          if (build < 0) continue;
          building.add('${p.basenameWithoutExtension(workflow)} $job');
          expect(
            lines.take(build),
            anyOf(
              contains('dart run tool/codegen.dart'),
              contains('tool/check.sh'),
            ),
            reason: '$where builds the app before any codegen',
          );
        }
      }
      expect(
        building,
        unorderedEquals([
          for (final job in ['build', 'build-linux', 'smoke-mobile']) 'ci $job',
          // The device suite under xvfb (plan 2K, Ruling 2K-7). The host leg's
          // `flutter test --run-skipped` starts no app.
          'compat desktop',
          'kit-goldens goldens',
          for (final workflow in ['preview', 'release'])
            for (final job in ['android', 'ios', 'macos', 'windows', 'linux'])
              '$workflow $job',
        ]),
      );
    });
  });
}

/// The platforms of CI's build matrix, as the full matrix lists them.
const _everyPlatform = ['Android', 'Windows', 'macOS', 'iOS'];

/// The platforms CI's `changes` job picks for a pull request that changes
/// [changedFiles].
List<String> _pullRequestMatrix(String changedFiles) => [
  for (final entry
      in jsonDecode(_picks(changedFiles)['matrix']!) as List<Object?>)
    (entry! as Map<String, Object?>)['name']! as String,
];

/// The outputs of CI's `changes` job for an [event] that changes
/// [changedFiles], one path to a line: its script, run under bash with a `git`
/// that lists those files. The list goes through a file, as one too long for
/// an environment variable must.
///
/// The file's path travels in `PICK_CHANGED_LIST`, never `CHANGED`: the script
/// assigns its own `CHANGED`, and a variable imported from the environment
/// stays exported when it is assigned. The whole list would then sit in the
/// environment of every command the script starts, and Linux will not start
/// one whose environment holds a string over 128 KiB: `grep` here.
Map<String, String> _picks(
  String changedFiles, {
  String event = 'pull_request',
}) {
  final scratch = Directory.systemTemp.createTempSync('pick_matrix_');
  addTearDown(() => scratch.deleteSync(recursive: true));
  final changed = File('${scratch.path}/changed')
    ..writeAsStringSync('$changedFiles\n');
  final bin = Directory('${scratch.path}/bin')..createSync();
  File('${bin.path}/git')
      .writeAsStringSync('#!/bin/sh\ncat "\$PICK_CHANGED_LIST"\n');
  Process.runSync('chmod', ['+x', '${bin.path}/git']);
  final output = File('${scratch.path}/output')..createSync();
  final result = Process.runSync(
    'bash',
    ['-e', '-c', matrixPicker(_ci)],
    workingDirectory: scratch.path,
    environment: {
      'EVENT_NAME': event,
      'BASE_SHA': 'base',
      'GITHUB_OUTPUT': output.path,
      'PICK_CHANGED_LIST': changed.path,
      'PATH': '${bin.path}:${Platform.environment['PATH']}',
    },
  );
  expect(result.exitCode, 0, reason: '${result.stderr}');
  final outputs = <String, String>{};
  for (final line in output.readAsLinesSync()) {
    final name = line.substring(0, line.indexOf('='));
    expect(outputs, isNot(contains(name)), reason: 'written twice');
    outputs[name] = line.substring(name.length + 1);
  }
  return outputs;
}

/// The YAML file at [path], decoded.
YamlMap _workflow(String path) =>
    loadYaml(File(path).readAsStringSync()) as YamlMap;

/// The steps of [job] in [workflow], as the workflow declares them, in order.
List<YamlMap> _steps(String workflow, String job) =>
    (((_workflow(workflow)['jobs'] as YamlMap)[job] as YamlMap)['steps']
            as YamlList)
        .cast<YamlMap>();

/// The names of the jobs in [workflow].
Iterable<String> _jobs(String workflow) =>
    (_workflow(workflow)['jobs'] as YamlMap).keys.cast<String>();

/// The JSON that each "Generate dart-defines file" step of [workflow] writes,
/// decoded, in job order. A build fails on a file that is not JSON, so the
/// decoding is part of the check.
List<Map<String, Object?>> _defineFiles(String workflow) => [
  for (final job in _jobs(workflow))
    for (final run in jobRuns(workflow, job))
      for (final m in RegExp(
        r"<< 'JSON_EOF'\n(.*?)\nJSON_EOF",
        dotAll: true,
      ).allMatches(run))
        jsonDecode(m[1]!) as Map<String, Object?>,
];

const _ci = '.github/workflows/ci.yml';
const _kitGoldens = '.github/workflows/kit-goldens.yml';
const _preview = '.github/workflows/preview.yml';
const _release = '.github/workflows/release.yml';

/// The one line of [runs] that holds [command].
String _line(List<String> runs, String command) => runs
    .expand((r) => r.split('\n'))
    .singleWhere((line) => line.contains(command));

/// The app the macOS job re-signs: its `APP_PATH`.
String _appPath(List<String> runs) =>
    RegExp(r'APP_PATH="([^"]+)"').firstMatch(runs.join('\n'))![1]!;

/// Expects the macOS job's [runs] to read the build from the [products] folder
/// alone, and to put the app [name] in the DMG under its own name, and in the
/// ZIP where there is one. A release has none: v2.0.0 to v2.2.1 would take it on
/// Windows.
void _expectPackages(
  List<String> runs,
  String products,
  String name, {
  bool zip = true,
}) {
  final all = runs.join('\n');
  expect(
    {
      for (final m in RegExp(r'Build/Products/([^/\s"]+)').allMatches(all))
        m[1],
    },
    {products},
  );
  expect(
    all,
    allOf(
      contains('cp -R "$name.app" dmg_temp/'),
      contains('-volname "$name"'),
      zip
          ? matches(
              RegExp('zip -ry "[^"]+\\.zip" "${RegExp.escape(name)}\\.app"'),
            )
          : isNot(contains('.zip')),
    ),
  );
}
