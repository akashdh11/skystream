/// The identity each build carries, pinned in the native configuration.
///
/// A dev or preview build must install beside the production app (v2.9) and
/// never touch its data, so the identity that separates them lives in the build
/// files and not in Dart. Each group reads one platform's configuration.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_core/sky_core.dart';
import 'package:yaml/yaml.dart';

import 'support/workflows.dart';
import 'support/xcode_project.dart';

/// The body of the `create("name")` flavor block in [gradle], up to its
/// closing brace.
String _flavor(String gradle, String name) {
  final start = gradle.indexOf('create("$name")');
  return gradle.substring(start, gradle.indexOf('}', start));
}

void main() {
  group('android', () {
    final gradle = File('android/app/build.gradle.kts').readAsStringSync();
    test('production keeps dev.akash.skystream and the SkyStream label', () {
      expect(gradle, contains('applicationId = "dev.akash.skystream"'));
      expect(
        _flavor(gradle, 'production'),
        allOf(
          isNot(contains('applicationIdSuffix')),
          contains('manifestPlaceholders["appLabel"] = "SkyStream"'),
        ),
      );
    });
    test(
      'preview adds .preview and the SkyStream Preview label',
      () => expect(
        _flavor(gradle, 'preview'),
        allOf(
          contains('applicationIdSuffix = ".preview"'),
          contains('manifestPlaceholders["appLabel"] = "SkyStream Preview"'),
        ),
      ),
    );
    test('the manifest takes its label from the flavor, and CloudStream keeps app_name', () {
      expect(
        File('android/app/src/main/AndroidManifest.xml').readAsStringSync(),
        contains(r'android:label="${appLabel}"'),
      );
      expect(
        File('android/app/src/main/res/values/strings.xml').readAsStringSync(),
        contains('>CloudStream<'),
      );
    });
  });

  for (final platform in ['ios', 'macos']) {
    group(platform, () {
      final pbxproj = File('$platform/Runner.xcodeproj/project.pbxproj')
          .readAsStringSync();
      final configs = runnerConfigurations(pbxproj);
      const six = {
        'Debug-preview',
        'Profile-preview',
        'Release-preview',
        'Debug-production',
        'Profile-production',
        'Release-production',
      };
      String id(String name) => platform == 'ios'
          ? configs[name]!['PRODUCT_BUNDLE_IDENTIFIER']!
          : xcconfigValue(
              'macos/Runner/Configs/${configs[name]!['base']}',
              'PRODUCT_BUNDLE_IDENTIFIER',
            );
      test(
        'the Runner target has the six flavor configurations and no unflavored one',
        () => expect(configs.keys.toSet(), six),
      );
      test('preview configurations use dev.akash.skystream.preview', () {
        for (final n in six.where((n) => n.endsWith('-preview'))) {
          expect(id(n), 'dev.akash.skystream.preview', reason: n);
        }
      });
      test('production configurations keep dev.akash.skystream', () {
        for (final n in six.where((n) => n.endsWith('-production'))) {
          expect(id(n), 'dev.akash.skystream', reason: n);
        }
      });
      // A base xcconfig that Xcode cannot find drops Flutter's and CocoaPods'
      // settings from the build, and a file name alone cannot show it: the
      // path runs through the groups the file sits in.
      test('each Runner configuration builds on an xcconfig that exists', () {
        final bases = runnerBasePaths(pbxproj);
        expect(bases.keys.toSet(), six);
        for (final MapEntry(key: name, value: path) in bases.entries) {
          expect(
            File('$platform/$path').existsSync(),
            isTrue,
            reason: '$name builds on $platform/$path',
          );
        }
      });
      test('the shared schemes are preview and production', () {
        final dir = Directory(
          '$platform/Runner.xcodeproj/xcshareddata/xcschemes',
        );
        expect(dir.listSync().map((f) => p.basename(f.path)).toSet(), {
          'preview.xcscheme',
          'production.xcscheme',
        });
        expect(
          File('${dir.path}/preview.xcscheme').readAsStringSync(),
          contains('buildConfiguration = "Release-preview"'),
        );
      });
      test('CocoaPods maps all six configurations', () {
        final podfile = File('$platform/Podfile').readAsStringSync();
        for (final n in six) {
          expect(
            podfile,
            contains("'$n' => :${n.startsWith('Debug') ? 'debug' : 'release'}"),
            reason: n,
          );
        }
      });
    });
  }
  test('iOS shows SkyStream Preview on the home screen', () {
    expect(
      File('ios/Runner/Info.plist').readAsStringSync(),
      contains(r'<string>$(APP_DISPLAY_NAME)</string>'),
    );
    expect(
      runnerConfigurations(
        File('ios/Runner.xcodeproj/project.pbxproj').readAsStringSync(),
      )['Release-preview']!['APP_DISPLAY_NAME'],
      'SkyStream Preview',
    );
  });
  test(
    'the macOS preview app has its own name',
    () => expect(
      xcconfigValue(
        'macos/Runner/Configs/AppInfo-preview.xcconfig',
        'PRODUCT_NAME',
      ),
      'SkyStream Preview',
    ),
  );
  test('the macOS unit tests run inside the app their flavor builds', () {
    final pbxproj = File('macos/Runner.xcodeproj/project.pbxproj')
        .readAsStringSync();
    final runner = runnerConfigurations(pbxproj);
    final tests = targetConfigurations(pbxproj, 'RunnerTests');
    expect(tests.keys.toSet(), runner.keys.toSet());
    for (final MapEntry(key: name, value: settings) in tests.entries) {
      final app = xcconfigValue(
        'macos/Runner/Configs/${runner[name]!['base']}',
        'PRODUCT_NAME',
      );
      final host =
          '\$(BUILT_PRODUCTS_DIR)/$app.app/'
          '\$(BUNDLE_EXECUTABLE_FOLDER_PATH)/$app';
      // Production's host has always been spelled skystream.app, which the
      // case-insensitive disk resolves to SkyStream.app.
      expect(
        settings['TEST_HOST'],
        name.endsWith('-preview') ? host : equalsIgnoringCase(host),
        reason: name,
      );
      expect(settings['BUNDLE_LOADER'], r'$(TEST_HOST)', reason: name);
    }
  });

  // On Windows and Linux, CMake reads the channel from what flutter_tools hands
  // it, `--dart-define=SKYSTREAM_CHANNEL=…` or else `--flavor`, to set the
  // identity every plugin places its data by.
  group('desktop', () {
    const cmakeFiles = ['linux/CMakeLists.txt', 'windows/CMakeLists.txt'];
    test("CMake looks for the define's real encoding", () {
      final token = base64Encode(utf8.encode('SKYSTREAM_CHANNEL=preview'));
      for (final f in cmakeFiles) {
        expect(File(f).readAsStringSync(), contains(token), reason: f);
      }
    });
    // flutter_tools writes the build's defines and flavor into
    // flutter/ephemeral/generated_config.cmake, and CMake reads the channel
    // from it before the plugins are added. A build that names neither stops,
    // where Dart would take production: every build names its channel.
    test('CMake reads the channel the way AppChannel.resolve does, and stops '
        'a build that names none', () {
      const cases = <(List<String>, String?)>[
        ([], null),
        ([], 'preview'),
        ([], 'production'),
        (['SKYSTREAM_CHANNEL=preview'], null),
        (['SKYSTREAM_CHANNEL=production'], null),
        (['SKYSTREAM_CHANNEL=production'], 'preview'),
        (['SKYSTREAM_CHANNEL=preview'], 'production'),
        (['TMDB_API_KEY=x', 'SKYSTREAM_CHANNEL=preview'], null),
        (['TMDB_API_KEY=x'], null),
        // Dart reads an empty define as none, so the flavor decides, and with
        // no flavor either the build names no channel.
        (['SKYSTREAM_CHANNEL='], 'preview'),
        (['SKYSTREAM_CHANNEL='], null),
        // Three bytes encode to four characters, so these defines' encodings
        // end with a SKYSTREAM_CHANNEL define's, which they are not.
        (['XYZSKYSTREAM_CHANNEL=preview'], null),
        (['XYZSKYSTREAM_CHANNEL=production'], 'preview'),
      ];
      for (final f in cmakeFiles) {
        final cmake = File(f).readAsStringSync();
        AppChannel? channel(List<String> defines, String? flavor) =>
            _cmakeChannel(cmake, _generatedConfig(defines, flavor));

        expect(channel([], 'preview'), AppChannel.preview, reason: f);
        expect(
          channel(['SKYSTREAM_CHANNEL=production'], 'preview'),
          AppChannel.production,
          reason: f,
        );
        expect(
          channel(['SKYSTREAM_CHANNEL=preview'], null),
          AppChannel.preview,
          reason: f,
        );
        // A release names production with the define alone.
        expect(
          channel(['SKYSTREAM_CHANNEL=production'], null),
          AppChannel.production,
          reason: f,
        );
        expect(channel([], null), isNull, reason: '$f: nothing set stops');
        for (final (defines, flavor) in cases) {
          final define = _defineValue(defines, 'SKYSTREAM_CHANNEL');
          expect(
            channel(defines, flavor),
            define.isEmpty && flavor == null
                ? isNull
                : AppChannel.resolve(
                    channelDefine: define,
                    flavorDefine: flavor ?? '',
                  ),
            reason: '$f, defines $defines, flavor $flavor',
          );
        }
        // Values AppChannel rejects are production natively.
        expect(
          channel(['SKYSTREAM_CHANNEL=previews'], null),
          AppChannel.production,
          reason: f,
        );
        expect(channel([], 'previews'), AppChannel.production, reason: f);
        // With no generated config, as before flutter_tools has written one,
        // the lines leave the build production.
        expect(_cmakeChannel(cmake, null), AppChannel.production, reason: f);
        expect(
          cmake,
          contains(
            'message(FATAL_ERROR "SkyStream desktop builds name their channel: '
            '--flavor preview for development, or '
            '--dart-define=SKYSTREAM_CHANNEL=production for a release.")',
          ),
          reason: f,
        );
      }
    });
    test('Linux preview uses its own application ID', () {
      final cmake = File('linux/CMakeLists.txt').readAsStringSync();
      expect(
        cmake,
        allOf(
          contains('set(APPLICATION_ID "dev.akash.skystream.preview")'),
          contains('set(APPLICATION_ID "dev.akash.skystream")'),
        ),
      );
      expect(
        _branch(cmake, 'if(SKYSTREAM_PREVIEW)'),
        contains('set(APPLICATION_ID "dev.akash.skystream.preview")'),
      );
      // flutter_tools reads the first such line as the app's ID
      // (LinuxProject.applicationId), so it is production's.
      final pattern = RegExp(
        r'''^\s*set\s*\(\s*APPLICATION_ID\s*"(.*)"\s*\)\s*$''',
      );
      expect(
        cmake.split('\n').map(pattern.firstMatch).nonNulls.first[1],
        'dev.akash.skystream',
      );
    });
    // path_provider takes a folder named for the application ID only when it
    // exists, and otherwise one named for the binary, skystream, which
    // production may already have (path_provider_linux's
    // getApplicationSupportPath and getApplicationCachePath).
    test('a Linux preview build makes its own folders before Dart looks', () {
      final runner = File('linux/runner/my_application.cc').readAsStringSync();
      expect(
        runner,
        allOf(
          contains('g_mkdir_with_parents'),
          contains('g_get_user_data_dir()'),
          contains('g_get_user_cache_dir()'),
        ),
      );
      expect(
        _branch(
          File('linux/runner/CMakeLists.txt').readAsStringSync(),
          'if(SKYSTREAM_PREVIEW)',
        ),
        contains('-DSKYSTREAM_PREVIEW=1'),
      );
    });
    test('the window has the name as people write it', () {
      final windows = File('windows/runner/main.cpp').readAsStringSync();
      expect(windows, contains('title = L"SkyStream";'));
      expect(windows, contains('title = L"SkyStream Preview";'));
      final linux = File('linux/CMakeLists.txt').readAsStringSync();
      expect(linux, contains('set(SKYSTREAM_TITLE "SkyStream")'));
      expect(linux, contains('set(SKYSTREAM_TITLE "SkyStream Preview")'));
      expect(
        File('linux/runner/my_application.cc').readAsStringSync(),
        contains('gtk_window_set_title(window, SKYSTREAM_TITLE);'),
      );
    });

    test('Windows preview names its data folder SkyStream Preview', () {
      final rc = File('windows/runner/Runner.rc').readAsStringSync();
      expect(
        rc,
        allOf(
          contains('#define SKYSTREAM_PRODUCT_NAME "SkyStream Preview"'),
          contains('VALUE "ProductName", SKYSTREAM_PRODUCT_NAME'),
        ),
      );
      expect(
        _branch(rc, '#ifdef SKYSTREAM_PREVIEW'),
        contains('#define SKYSTREAM_PRODUCT_NAME "SkyStream Preview"'),
      );
      expect(
        _branch(
          File('windows/runner/CMakeLists.txt').readAsStringSync(),
          'if(SKYSTREAM_PREVIEW)',
        ),
        contains(r'PRIVATE "SKYSTREAM_PREVIEW=1"'),
      );
    });
    test('the preview installer has its own AppId', () {
      final iss = File('windows/packaging/exe/setup.iss').readAsStringSync();
      final preview = _branch(iss, '#if Channel == "preview"');
      expect(preview, contains('0976E0AE-4D15-4271-9FDF-AEE32DB0F11C'));
      expect(iss, contains('{{DA3F45DE-00B2-4EFC-81B0-BA101DCA73E8}'));
      expect(preview, isNot(contains('DA3F45DE-00B2-4EFC-81B0-BA101DCA73E8')));
    });
    // fastforge names a .deb's files after BINARY_NAME, so a preview .deb
    // would overwrite the installed skystream package. Preview testers on Linux
    // use the AppImage, which runs under the preview's own application ID.
    test('the preview build ships no deb', () {
      const preview = '.github/workflows/preview.yml';
      // What each step runs, without its shell comments, and what it hands its
      // action, such as the upload's paths. A job that calls a reusable
      // workflow has no steps of its own (plan 2A's `go` job calls
      // go-artifacts.yml), so it is read through the workflow it calls.
      List<String> stepsOf(String path) {
        final jobs =
            (loadYaml(File(path).readAsStringSync()) as YamlMap)['jobs']
                as YamlMap;
        return [
          for (final job in jobs.keys.cast<String>())
            ...switch ((jobs[job] as YamlMap)['uses']) {
              final String called when called.startsWith('./') => stepsOf(
                called.substring(2),
              ),
              _ => [
                ...jobRuns(path, job),
                for (final step
                    in ((jobs[job] as YamlMap)['steps'] as YamlList?)
                            ?.cast<YamlMap>() ??
                        const <YamlMap>[])
                  if (step['with'] != null) '${step['with']}',
              ],
            },
        ];
      }

      final steps = stepsOf(preview);
      expect(
        steps.any((s) => s.contains('go test -race')),
        isTrue,
        reason: 'the go job is read through go-artifacts.yml',
      );
      expect(steps.where((s) => s.contains('.deb')), isEmpty);
      expect(
        steps.where((s) => RegExp(r'--targets[= ]\S*deb').hasMatch(s)),
        isEmpty,
      );
    });
    test('the preview AppImage carries its own desktop entry', () {
      const dir = 'linux/packaging/appimage';
      const id = 'dev.akash.skystream.preview';
      for (final name in ['$id.desktop', '$id.metainfo.xml']) {
        expect(File('$dir/$name').existsSync(), isTrue, reason: name);
      }
      expect(
        File('$dir/$id.desktop').readAsStringSync(),
        allOf(
          contains('StartupWMClass=$id'),
          contains('Icon=$id'),
          contains('Name=SkyStream Preview'),
        ),
      );
      expect(
        File('$dir/$id.metainfo.xml').readAsStringSync(),
        allOf(
          contains('<id>$id</id>'),
          contains('<launchable type="desktop-id">$id.desktop</launchable>'),
        ),
      );
    });
    test(
      'WebView2 data follows the product name',
      () => expect(
        File('packages/challenge_browser/windows/challenge_browser_plugin.cpp')
            .readAsStringSync(),
        allOf(contains('GetFileVersionInfoW'), contains('ProductName')),
      ),
    );
  });
}

/// The channel that the channel lines of the top-level CMakeLists.txt [cmake]
/// give a build from the generated config [config], or `null` when they stop
/// the build. A [config] of `null` is no file at all.
///
/// The lines run from `set(SKYSTREAM_PREVIEW FALSE)` to the end of the
/// `if(EXISTS …)` block, and this runs their `if`, `elseif`, `else`,
/// `set(SKYSTREAM_PREVIEW …)` and `message(FATAL_ERROR …)` lines the way CMake
/// does. A condition is the config's `EXISTS` or a `MATCHES` on its text,
/// either of them behind a `NOT`. A `MATCHES` runs through Dart's [RegExp]: the
/// patterns use only literals, classes and escaped parentheses, which the two
/// engines read alike. A condition of any other form fails the test.
AppChannel? _cmakeChannel(String cmake, String? config) {
  final lines = cmake.split('\n').map((line) => line.trim()).toList();
  final start = lines.indexOf('set(SKYSTREAM_PREVIEW FALSE)');
  expect(start, isNonNegative, reason: 'no set(SKYSTREAM_PREVIEW FALSE)');
  bool condition(String text) {
    // CMake binds NOT more loosely than EXISTS and MATCHES.
    if (text.startsWith('NOT ')) return !condition(text.substring(4));
    if (text.startsWith('EXISTS ')) return config != null;
    final match = RegExp(r'^_flutter_config_text MATCHES "((?:[^"\\]|\\.)*)"$')
        .firstMatch(text);
    expect(match, isNotNull, reason: 'cannot read the condition $text');
    return RegExp(_cmakeUnescape(match![1]!)).hasMatch(config!);
  }

  var preview = false;
  // One entry per open if(): whether the code around it runs, whether one of
  // its branches has run, and whether the current branch runs.
  final open = <({bool outer, bool taken, bool runs})>[];
  for (final line in lines.skip(start)) {
    final branch = RegExp(r'^(if|elseif)\((.*)\)$').firstMatch(line);
    final running = open.isEmpty || open.last.runs;
    if (branch != null && branch[1] == 'if') {
      final runs = running && condition(branch[2]!);
      open.add((outer: running, taken: runs, runs: runs));
    } else if (branch != null) {
      final top = open.removeLast();
      final runs = top.outer && !top.taken && condition(branch[2]!);
      open.add((outer: top.outer, taken: top.taken || runs, runs: runs));
    } else if (line == 'else()') {
      final top = open.removeLast();
      open.add((outer: top.outer, taken: true, runs: top.outer && !top.taken));
    } else if (line == 'endif()') {
      open.removeLast();
      if (open.isEmpty) {
        return preview ? AppChannel.preview : AppChannel.production;
      }
    } else if (line.startsWith('message(FATAL_ERROR ') && running) {
      return null;
    } else if (line.startsWith('set(SKYSTREAM_PREVIEW ') && running) {
      preview = line == 'set(SKYSTREAM_PREVIEW TRUE)';
    }
  }
  fail('the channel lines never close their if()');
}

/// The value of a CMake quoted argument written as [quoted]: a `\` takes the
/// next character as it is, except in `\t`, `\n` and `\r`.
String _cmakeUnescape(String quoted) => quoted.replaceAllMapped(
  RegExp(r'\\(.)'),
  (m) => switch (m[1]!) {
    't' => '\t',
    'n' => '\n',
    'r' => '\r',
    final c => c,
  },
);

/// flutter/ephemeral/generated_config.cmake as flutter_tools 3.47.7 writes it
/// for a build with [defines] and [flavor] (writeGeneratedCmakeConfig in
/// cmake.dart). A flavor gets its own `set()` line, and flutter_command.dart
/// adds it to the defines after the user's, then the Flutter version's. Every
/// define is base64-encoded, and the list is joined with commas.
String _generatedConfig(List<String> defines, String? flavor) {
  final all = [
    ...defines,
    if (flavor != null) 'FLUTTER_APP_FLAVOR=$flavor',
    'FLUTTER_VERSION=3.47.7',
    'FLUTTER_CHANNEL=stable',
  ];
  return [
    '# Generated code do not commit.',
    'file(TO_CMAKE_PATH "/flutter" FLUTTER_ROOT)',
    'file(TO_CMAKE_PATH "/project" PROJECT_DIR)',
    '',
    'set(FLUTTER_VERSION "2.9.0" PARENT_SCOPE)',
    'set(FLUTTER_VERSION_MAJOR 2 PARENT_SCOPE)',
    'set(FLUTTER_VERSION_MINOR 9 PARENT_SCOPE)',
    'set(FLUTTER_VERSION_PATCH 0 PARENT_SCOPE)',
    'set(FLUTTER_VERSION_BUILD 0 PARENT_SCOPE)',
    if (flavor != null) 'set(FLUTTER_APP_FLAVOR "$flavor" PARENT_SCOPE)',
    '',
    '# Environment variables to pass to tool_backend.sh',
    'list(APPEND FLUTTER_TOOL_ENVIRONMENT',
    '  "FLUTTER_ROOT=/flutter"',
    '  "PROJECT_DIR=/project"',
    '  "DART_DEFINES=${all.map((d) => base64Encode(utf8.encode(d))).join(',')}"',
    '  "DART_OBFUSCATION=false"',
    if (flavor != null) '  "FLAVOR=$flavor"',
    ')',
    '',
  ].join('\n');
}

/// The value [defines] give [name], as `String.fromEnvironment` reads it: ''
/// when none does.
String _defineValue(List<String> defines, String name) {
  var value = '';
  for (final define in defines) {
    if (define.startsWith('$name=')) value = define.substring(name.length + 1);
  }
  return value;
}

/// The lines of [text] inside the branch that the line [opener] starts, up to
/// its `else` or its end. It reads CMake's `if(…)` and the C and Inno Setup
/// preprocessors' `#if…`, and expects no branch nested inside.
String _branch(String text, String opener) {
  final lines = text.split('\n');
  final start = lines.indexWhere((line) => line.trim() == opener);
  expect(start, isNonNegative, reason: 'no line "$opener"');
  final end = lines.indexWhere(
    (line) =>
        RegExp(r'^(#\s*(elif|else|endif)\b|(elseif|else|endif)\()')
            .hasMatch(line.trim()),
    start + 1,
  );
  expect(end, isNonNegative, reason: '"$opener" has no end');
  return lines.sublist(start + 1, end).join('\n');
}
