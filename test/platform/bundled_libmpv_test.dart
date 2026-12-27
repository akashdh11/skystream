/// The libmpv that the Windows and the Linux app bring along: that every
/// workflow building one of them puts it in place first, and that the Linux
/// packages ask the system for what it needs.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import 'support/workflows.dart';

const _libmpv = './.github/workflows/libmpv.yml';
const _action = './.github/actions/libmpv';

/// What libmpv.so.2 links with, by package: what the app has to ask a Debian or
/// an Ubuntu for.
const _packages = {
  'libEGL.so.1': 'libegl1',
  'libXpresent.so.1': 'libxpresent1',
  'libXss.so.1': 'libxss1',
  'libpulse.so.0': 'libpulse0',
  'libva-drm.so.2': 'libva-drm2',
  'libva-wayland.so.2': 'libva-wayland2',
  'libva-x11.so.2': 'libva-x11-2',
  'libva.so.2': 'libva2',
};

/// And what is there with the app's other needs: libgtk-3-0 depends on it. Or it
/// is `libasound2`, which newer systems call `libasound2t64`: the .deb asks for
/// it, and the README and AppRun name it in words.
const _thereAnyway = {
  'libX11.so.6',
  'libXext.so.6',
  'libXfixes.so.3',
  'libXrandr.so.2',
  'libasound.so.2',
  'libc.so.6',
  'libfontconfig.so.1',
  'libfreetype.so.6',
  'libfribidi.so.0',
  'libharfbuzz.so.0',
  'libm.so.6',
  'libwayland-client.so.0',
  'libwayland-cursor.so.0',
  'libwayland-egl.so.1',
  'libxkbcommon.so.0',
  'libz.so.1',
};

YamlMap _yaml(String path) =>
    loadYaml(File(path).readAsStringSync()) as YamlMap;

List<YamlMap> _stepsOf(YamlMap job) =>
    ((job['steps'] as YamlList?) ?? const []).cast<YamlMap>().toList();

/// Whether [script] builds the Windows or the Linux app, or runs it. CI's build
/// job runs its matrix's `build`, which has Windows in it.
bool _makesDesktopApp(String script) => RegExp(
  r'^\s*(flutter build (windows|linux)|fastforge package|\$\{\{ matrix\.build \}\})|-d linux',
  multiLine: true,
).hasMatch(script);

/// Where the app for Windows or Linux is built, with the libmpv it takes: for
/// which system and architecture, and in which of the job's legs, if not in all.
const _builds = {
  'ci/build': ('windows', 'x64', "matrix.name == 'Windows'"),
  'ci/build-linux': ('linux', r'${{ matrix.java_arch }}', null),
  'compat/desktop': ('linux', 'x64', null),
  'preview/linux': ('linux', r'${{ matrix.arch }}', null),
  'preview/windows': ('windows', r'${{ matrix.arch }}', null),
  'release/linux': ('linux', r'${{ matrix.arch }}', null),
  'release/windows': ('windows', r'${{ matrix.arch }}', null),
};

void main() {
  group('a workflow', () {
    final found = <String>{};
    for (final file in Directory('.github/workflows').listSync()) {
      final path = p.relative(file.path);
      final jobs = _yaml(path)['jobs'] as YamlMap;
      for (final MapEntry(:key, :value) in jobs.entries) {
        final job = value as YamlMap;
        final steps = _stepsOf(job);
        final makes = steps.indexWhere((s) => _makesDesktopApp('${s['run']}'));
        if (makes < 0) continue;
        final name = '${p.basenameWithoutExtension(path)}/$key';
        found.add(name);
        test('$name has libmpv in place before it builds the app', () {
          final gets = steps.where((s) => s['uses'] == _action).toList();
          expect(gets, hasLength(1));
          expect(steps.indexOf(gets.single), lessThan(makes));
          final asked = gets.single['with'] as YamlMap;
          expect((
            asked['system'],
            asked['arch'],
            gets.single['if'],
          ), _builds[name]);
          // Without it a build that lacks libmpv only warns.
          final all = _yaml(path)['env'] as YamlMap;
          expect(all['SKY_PLAYER_MPV_REQUIRE_BUNDLED'], '1');
          expect(
            asked['key'],
            '\${{ needs.libmpv.outputs.${asked['system']} }}',
          );
          expect(job['needs'], contains('libmpv'));

          // Built from the very commit that this job checks out.
          final build = jobs['libmpv'] as YamlMap;
          expect(build['uses'], _libmpv);
          final checkout = steps.singleWhere(
            (s) => '${s['uses']}'.startsWith('actions/checkout@'),
          );
          expect(
            (build['with'] as YamlMap?)?['ref'],
            (checkout['with'] as YamlMap?)?['ref'],
          );
        });
      }
    }
    test('is looked at wherever the app for Windows or Linux is built', () {
      expect(found, _builds.keys.toSet());
    });
  });

  group('the action', () {
    late Directory scratch;
    setUp(() => scratch = Directory.systemTemp.createTempSync('libmpv_'));
    tearDown(() => scratch.deleteSync(recursive: true));

    final steps =
        ((_yaml('$_action/action.yml')['runs'] as YamlMap)['steps'] as YamlList)
            .cast<YamlMap>();
    String script(String name) =>
        '${steps.singleWhere((s) => s['name'] == name)['run']}';

    /// Runs the step [name] as GitHub does, and gives what it wrote for the
    /// steps after it.
    (ProcessResult, String) run(String name, Map<String, String> environment) {
      final said = File('${scratch.path}/said')..writeAsStringSync('');
      final result = Process.runSync(
        'bash',
        ['-e', '-c', script(name)],
        workingDirectory: scratch.path,
        environment: {
          ...environment,
          'GITHUB_OUTPUT': said.path,
          'GITHUB_ENV': said.path,
        },
      );
      return (result, said.readAsStringSync());
    }

    test('asks for the files under the names libmpv.yml gives them, for the '
        "folder the app's build looks in", () {
      final publish = (_yaml(_libmpv)['jobs'] as YamlMap)['publish'] as YamlMap;
      final built = {
        for (final entry
            in ((publish['strategy'] as YamlMap)['matrix']
                    as YamlMap)['include']
                as YamlList)
          '${(entry as YamlMap)['system']}-${entry['arch']}',
      };
      final asked = <String>{};
      for (final (system, arch) in [
        ('windows', 'x64'),
        ('linux', 'x64'),
        ('linux', 'arm64'),
        // Java's name for it, which CI's matrix has.
        ('linux', 'aarch64'),
      ]) {
        final (result, said) = run('Name the Artifact', {
          'SYSTEM': system,
          'ARCH': arch,
          'KEY': 'abc',
        });
        expect(result.exitCode, 0, reason: '${result.stderr}');
        final machine = RegExp(
          '^artifact=libmpv-$system-(.*)-abc\$',
          multiLine: true,
        ).firstMatch(said)![1];
        final folder = 'packages/sky_player_mpv/$system/prebuilt/$machine';
        expect(said, contains('dir=$folder\n'));
        expect(Directory('${scratch.path}/$folder').existsSync(), isTrue);
        expect(
          File('packages/sky_player_mpv/$system/CMakeLists.txt')
              .readAsStringSync(),
          contains('SKY_PLAYER_MPV_ARCH $machine)'),
        );
        asked.add('$system-$machine');
      }
      expect(asked, built);
      final (result, _) = run('Name the Artifact', {
        'SYSTEM': 'windows',
        'ARCH': 'arm64',
        'KEY': 'abc',
      });
      expect(result.exitCode, isNot(0));
    });

    test('takes them only when their sums are right', () {
      final file = File('${scratch.path}/libmpv.so.2')
        ..writeAsStringSync('good');
      final sum = Process.runSync('sha256sum', [
        'libmpv.so.2',
      ], workingDirectory: scratch.path);
      File('${scratch.path}/SHA256SUMS').writeAsStringSync('${sum.stdout}');
      final (good, _) = run('Check libmpv', {'DIR': '.'});
      expect(good.exitCode, 0, reason: '${good.stderr}');

      file.writeAsStringSync('damaged');
      final (bad, _) = run('Check libmpv', {'DIR': '.'});
      expect(bad.exitCode, isNot(0));
    });

    test("the app's build insists on them where the workflows say so", () {
      expect(
        File('packages/sky_player_mpv/cmake/bundled_libmpv.cmake')
            .readAsStringSync(),
        contains(r'if("$ENV{SKY_PLAYER_MPV_REQUIRE_BUNDLED}" STREQUAL "")'),
      );
    });
  });

  // A preview builds any branch, whose own scripts name the key: a release would
  // take what they built, and so would who fetches master's.
  test("only a build of the caller's own commit is kept in the cache, and "
      'another has names of its own', () {
    final workflow = _yaml(_libmpv);
    final jobs = (workflow['jobs'] as YamlMap).cast<String, YamlMap>();
    final caches = [
      for (final job in jobs.values)
        for (final step in _stepsOf(job))
          if ('${step['uses']}' case final uses
              when uses.startsWith('actions/cache'))
            (uses.split('@').first, '${step['if']}'),
    ];
    expect(caches, [
      ('actions/cache/restore', 'null'),
      (
        'actions/cache/save',
        "steps.cache.outputs.cache-hit != 'true' && inputs.ref == ''",
      ),
    ]);

    const file = r'libmpv-${{ matrix.system }}-${{ matrix.arch }}-';
    const mark = r'${{ needs.key.outputs.mark }}';
    const key = r'${{ needs.key.outputs[matrix.system] }}';
    final build = jobs['build']!['env'] as YamlMap;
    expect(
      (jobs['key']!['outputs'] as YamlMap)['mark'],
      r"${{ inputs.ref != '' && 'preview-' || '' }}",
    );
    expect(build['CACHE'], '$file$key');
    for (final step in _stepsOf(jobs['build']!)) {
      if ('${step['uses']}'.startsWith('actions/cache')) {
        expect((step['with'] as YamlMap)['key'], r'${{ env.CACHE }}');
      }
    }
    expect(build['ARTIFACT'], '$file$mark$key');
    expect((jobs['publish']!['env'] as YamlMap)['ARTIFACT'], '$file$mark$key');
    expect(
      [
        for (final step in _stepsOf(jobs['load']!))
          if ('${step['uses']}'.startsWith('actions/download-artifact'))
            (step['with'] as YamlMap)['name'],
      ],
      ['$file$mark$key-unchecked'],
    );
    final outputs =
        ((workflow['on'] as YamlMap)['workflow_call'] as YamlMap)['outputs']
            as YamlMap;
    for (final system in ['linux', 'windows']) {
      expect(
        (outputs[system] as YamlMap)['value'],
        '\${{ jobs.key.outputs.mark }}\${{ jobs.key.outputs.$system }}',
      );
    }
  });

  group('the Linux packages', () {
    // The check that every libmpv.so.2 passes: it links with these, no more and
    // no fewer.
    final needs = RegExp(r"^NEEDS='([^']*)'", multiLine: true)
        .firstMatch(
          File('packages/sky_player_mpv/tool/check_libmpv_linux.sh')
              .readAsStringSync(),
        )![1]!
        .split(RegExp(r'\s+'))
        .toSet();

    test('have a package for all that libmpv.so.2 links with', () {
      expect(needs, {..._packages.keys, ..._thereAnyway});
    });

    test('the .deb, the README and the smoke run name them all', () {
      final deb = _yaml('linux/packaging/deb/make_config.yaml');
      expect(deb['dependencies'], containsAll(_packages.values));
      expect(
        deb['dependencies'],
        containsAll(['libgtk-3-0', 'libasound2t64 | libasound2']),
      );
      final install = RegExp(r'sudo apt install libwebkit2gtk(?:.*\\\n)*.*')
          .firstMatch(File('README.md').readAsStringSync())![0]!
          .split(RegExp(r'\s+'));
      expect(install, containsAll(_packages.values));
      for (final workflow in ['release', 'preview']) {
        final run = jobRuns(
          '.github/workflows/$workflow.yml',
          'linux',
        ).singleWhere((r) => r.contains('build_appimage.sh'));
        final (before, after) = (
          run.substring(0, run.indexOf('build_appimage.sh')),
          run.substring(run.indexOf('build_appimage.sh')),
        );
        expect(before.split(RegExp(r'\s+')), containsAll(_packages.values));
        // Off the system again before the image starts, so that it runs on what
        // it brought along.
        expect(
          after.indexOf('dpkg --remove --force-depends libxpresent1 libxss1'),
          allOf(isPositive, lessThan(after.indexOf('xvfb-run'))),
        );
      }
    });

    group("the AppImage's start", () {
      late Directory scratch;
      setUp(() {
        scratch = Directory.systemTemp.createTempSync('apprun_');
        void program(String path, String text) {
          File('${scratch.path}/$path')
            ..createSync(recursive: true)
            ..writeAsStringSync('#!/bin/sh\n$text\n');
          Process.runSync('chmod', ['+x', '${scratch.path}/$path']);
        }

        program('opt/skystream/skystream', 'echo started');
        // It says of each file what the test wrote down for it.
        program('bin/ldd', r'cat "$LDD_SAYS/$(basename "$1")"');
        // No dialog may come up where the tests run.
        program('bin/zenity', '');
        program('bin/kdialog', '');
      });
      tearDown(() => scratch.deleteSync(recursive: true));

      ProcessResult start({
        List<String> app = const [],
        List<String> player = const [],
      }) {
        for (final (name, lacks) in [
          ('skystream', app),
          ('libmpv.so.2', player),
        ]) {
          File('${scratch.path}/$name').writeAsStringSync(
            [
              '\tlibc.so.6 => /lib/libc.so.6 (0x1)',
              for (final library in lacks) '\t$library => not found',
              '',
            ].join('\n'),
          );
        }
        return Process.runSync(
          'sh',
          ['linux/packaging/appimage/AppRun'],
          environment: {
            'APPDIR': scratch.path,
            'LDD_SAYS': scratch.path,
            // The order of its lines is the language's.
            'LC_ALL': 'C',
            'PATH': '${scratch.path}/bin:${Platform.environment['PATH']}',
          },
        );
      }

      test('goes on when nothing is missing', () {
        final result = start();
        expect((result.exitCode, result.stdout), (0, 'started\n'));
      });

      test('names the package of each library the player lacks', () {
        for (final MapEntry(key: library, value: package)
            in _packages.entries) {
          final result = start(player: [library]);
          expect(result.exitCode, 1, reason: library);
          expect(result.stdout, isEmpty, reason: library);
          final install = RegExp(r'sudo apt install (.*)')
              .firstMatch('${result.stderr}')![1]!;
          expect(install.split(' '), contains(package), reason: library);
        }
      });

      // Its package has two names, by the system's age, and apt refuses the
      // whole command over one that it doesn't know.
      test('names ALSA in words, not in the command', () {
        final result = start(player: ['libasound.so.2', 'libpulse.so.0']);
        expect(result.exitCode, 1);
        expect(
          result.stderr,
          allOf(
            contains('  • ALSA (libasound2, or libasound2t64 on newer'),
            contains('  sudo apt install libpulse0\n'),
          ),
        );
      });

      test('names what the app and its player lack in one go', () {
        final result = start(
          app: ['libsecret-1.so.0'],
          player: ['libva.so.2', 'libva-x11.so.2', 'libodd.so.1'],
        );
        expect(result.exitCode, 1);
        expect(result.stderr, '''
SkyStream can't start: it needs these from your system.

  • VA-API
  • libodd.so.1
  • libsecret

On Debian or Ubuntu, install them with:
  sudo apt install libsecret-1-0 libva-drm2 libva-wayland2 libva-x11-2 libva2

On other systems, install them with your package manager.
''');
      });
    });
  });
}
