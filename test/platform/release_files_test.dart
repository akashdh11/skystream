/// The files of a release (scripts/release_files.txt): that release.yml builds
/// just these, that scripts/draft_release.sh makes a draft of all of them or
/// none, and that each version people have finds its own file among them.
///
/// The versions before 3.0 can't be changed any more. How they choose is copied
/// here from their tags, `lib/core/services/update_service.dart`.
library;

import 'dart:io';

import 'package:collection/collection.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:skystream/common/updates/release.dart';
import 'package:skystream/common/updates/update_file.dart';
import 'package:yaml/yaml.dart';

const _systems = ['android', 'ios', 'macos', 'windows', 'linux'];

/// The lines of the list: a system, or `any`, and a name.
final List<(String, String)> _list = [
  for (final line in File('scripts/release_files.txt').readAsLinesSync())
    if (line.trim().isNotEmpty && !line.startsWith('#'))
      if (line.split(RegExp(r'\s+')) case [final system, final name])
        (system, name.replaceFirst('{version}', '3.0.0')),
];

final List<String> _names = [for (final (_, name) in _list) name];

/// What the updaters get to read: every file of the release, by name and
/// without regard to capitals, as GitHub lists them whatever the order of the
/// upload. "_" stands behind the letters. Seen on the releases of ripgrep, whose
/// ids are in another order, and of yt-dlp.
final List<String> _listed = [..._names, 'SHA256SUMS']
  ..sort((a, b) => a.toUpperCase().compareTo(b.toUpperCase()));

void main() {
  test('the list names every system, and no file twice', () {
    expect({for (final (system, _) in _list) system}, {..._systems, 'any'});
    expect(_names.toSet(), hasLength(_names.length));
    expect(_names.where((name) => name.contains('{')), isEmpty);
  });

  test('release.yml hands over the files of the list, and no other', () {
    expect(
      _handedOver(),
      unorderedEquals([
        for (final (system, name) in _list)
          if (system != 'any') name,
      ]),
    );
    // The last job makes this one (release_symbols_test.dart).
    expect(
      [
        for (final (system, name) in _list)
          if (system == 'any') name,
      ],
      ['skystream-symbols-v3.0.0.tar.xz'],
    );
  });

  test('one job alone may write to the release, after all the others', () {
    final workflow = loadYaml(
      File('.github/workflows/release.yml').readAsStringSync(),
    ) as YamlMap;
    expect(workflow['permissions'], {'contents': 'read'});
    final jobs = workflow['jobs'] as YamlMap;
    expect(
      [
        for (final MapEntry(:key, :value) in jobs.entries)
          if ((value as YamlMap)['permissions'] != null) key,
      ],
      ['release'],
    );
    expect(
      (jobs['release'] as YamlMap)['needs'],
      unorderedEquals(['version', ..._systems]),
    );
  });

  group('what a version takes from 3.0', () {
    test('3.0 itself, on every system', () {
      String? chosen(UpdateTarget target) => target.choose([
        for (final name in _listed)
          ReleaseFile(
            name: name,
            address: Uri.https('files.example', '/$name'),
            size: 1,
          ),
      ])?.name;
      expect(
        [
          chosen(const AndroidTarget(['arm64-v8a', 'armeabi-v7a'])),
          chosen(const AndroidTarget(['armeabi-v7a'])),
          chosen(const AndroidTarget(['x86_64', 'x86'])),
          chosen(const AndroidTarget(['x86'])),
          chosen(const WindowsTarget(isArm: false)),
          chosen(const WindowsTarget(isArm: true)),
          chosen(const MacTarget(isArm: false)),
          chosen(const MacTarget(isArm: true)),
          for (final install in LinuxInstall.values) ...[
            chosen(LinuxTarget(isArm: false, install: install)),
            chosen(LinuxTarget(isArm: true, install: install)),
          ],
        ],
        [
          'skystream-android-arm64-v8a-v3.0.0.apk',
          'skystream-android-armeabi-v7a-v3.0.0.apk',
          'skystream-android-x86_64-v3.0.0.apk',
          'skystream-android-universal-v3.0.0.apk',
          'SkyStream-Windows-x64-Setup-3.0.0.exe',
          'SkyStream-Windows-x64-Setup-3.0.0.exe',
          'skystream-macos-x64-v3.0.0.dmg',
          'skystream-macos-arm64-v3.0.0.dmg',
          'skystream-linux-x64-v3.0.0.AppImage',
          'skystream-linux_arm64-v3.0.0.AppImage',
          'skystream-linux-x64-v3.0.0.deb',
          'skystream-linux_arm64-v3.0.0.deb',
          'skystream-linux-x64-v3.0.0.tar.gz',
          'skystream-linux_arm64-v3.0.0.tar.gz',
        ],
      );
    });

    test('v2.2.5 to v2.9.0: the installer for the processor', () {
      expect(
        [
          _v225Android(_listed, ['arm64-v8a', 'armeabi-v7a', 'armeabi']),
          _v225Android(_listed, ['armeabi-v7a', 'armeabi']),
          _v225Android(_listed, ['x86_64', 'arm64-v8a', 'x86']),
          _v225Android(_listed, ['mips']),
          _v225Windows(_listed, isArm: false),
          _v225Windows(_listed, isArm: true),
          _v225Mac(_listed, 'arm64'),
          _v225Mac(_listed, 'x86_64'),
          _v225Linux(_listed, isArm: false),
          _v225Linux(_listed, isArm: true),
          for (final ending in ['.appimage', '.deb', '.tar.gz']) ...[
            _v290Linux(_listed, ending, isArm: false),
            _v290Linux(_listed, ending, isArm: true),
          ],
        ],
        [
          'skystream-android-arm64-v8a-v3.0.0.apk',
          'skystream-android-armeabi-v7a-v3.0.0.apk',
          'skystream-android-x86_64-v3.0.0.apk',
          'skystream-android-universal-v3.0.0.apk',
          'SkyStream-Windows-x64-Setup-3.0.0.exe',
          'SkyStream-Windows-x64-Setup-3.0.0.exe',
          'skystream-macos-arm64-v3.0.0.dmg',
          'skystream-macos-x64-v3.0.0.dmg',
          for (final ending in ['AppImage', 'AppImage', 'deb', 'tar.gz']) ...[
            'skystream-linux-x64-v3.0.0.$ending',
            'skystream-linux_arm64-v3.0.0.$ending',
          ],
        ],
      );
    });

    test('v2.0.0 to v2.2.1: the first with an ending they know is one that '
        'most devices run', () {
      String first(List<String> endings) =>
          _listed.firstWhere((name) => endings.any(name.endsWith));
      expect(
        [
          first(['.apk']),
          first(['.exe', '.msix', '.zip']),
          first(['.dmg', '.zip']),
          first(['.AppImage', '.deb']),
        ],
        [
          // The version code of the universal one is lower than what most of
          // them have installed: Android would refuse it.
          'skystream-android-arm64-v8a-v3.0.0.apk',
          'SkyStream-Windows-x64-Setup-3.0.0.exe',
          'skystream-macos-arm64-v3.0.0.dmg',
          'skystream-linux-x64-v3.0.0.AppImage',
        ],
      );
    });
  });

  group('the draft', () {
    late Directory scratch;
    late Directory files;
    late File calls;

    setUp(() {
      scratch = Directory.systemTemp.createTempSync('release_draft_');
      addTearDown(() => scratch.deleteSync(recursive: true));
      files = Directory('${scratch.path}/release')..createSync();
      calls = File('${scratch.path}/calls')..createSync();
    });

    void put(Iterable<String> names) {
      for (final name in names) {
        File('${files.path}/$name').writeAsStringSync(name);
      }
    }

    /// Runs the script with a `gh` that writes down what it is asked for.
    /// [found] are the releases it lists, each with its id, whether it is a
    /// draft, and its tag; null when it can't list them.
    (int, String, List<String>) draft({
      String version = 'v3.0.0',
      List<String> systems = _systems,
      List<String>? found = const [],
    }) {
      final bin = Directory('${scratch.path}/bin')..createSync();
      final gh = File('${bin.path}/gh')
        ..writeAsStringSync(
          '#!/bin/sh\n'
          'if [ "\$2" = --paginate ]; then\n'
          '${found == null ? 'exit 1' : [for (final line in found) 'echo "$line"', 'exit 0'].join('\n')}\n'
          'fi\n'
          'echo "\$*" >> "${calls.path}"\n',
        );
      Process.runSync('chmod', ['+x', gh.path]);
      final result = Process.runSync(
        'bash',
        ['scripts/draft_release.sh', version, files.path],
        environment: {
          'PATH': '${bin.path}:${Platform.environment['PATH']}',
          'SYSTEMS': systems.join('  '),
          'GITHUB_SHA': 'made-up-commit',
        },
      );
      return (
        result.exitCode,
        '${result.stdout}${result.stderr}',
        calls.readAsLinesSync(),
      );
    }

    test('holds every file, the sums last, and gets its title when all are '
        'there', () {
      put(_names);
      final (code, output, asked) = draft();
      expect(code, 0, reason: output);
      expect(
        asked.first,
        allOf(
          startsWith('release create v3.0.0 --draft --title v3.0.0 (files'),
          contains('CHANGELOG.md'),
          endsWith('--target made-up-commit'),
          isNot(contains('--prerelease')),
        ),
      );
      expect(asked.sublist(1, asked.length - 1), [
        for (final name in [..._names, 'SHA256SUMS'])
          'release upload v3.0.0 ${files.path}/$name',
      ]);
      expect(asked.last, 'release edit v3.0.0 --draft --title v3.0.0');
      expect([
        for (final line in File('${files.path}/SHA256SUMS').readAsLinesSync())
          line.split(RegExp(r'\s+\*?')).last,
      ], _names);
    });

    test('is not made when a file is missing, empty or not on the list', () {
      put(_names.skip(1));
      File('${files.path}/${_names[1]}').writeAsStringSync('');
      put(['TorrServer-windows-amd64.exe']);
      final (code, output, asked) = draft();
      expect(code, isNot(0));
      expect(
        output,
        allOf(
          contains('${_names[0]} is missing'),
          contains('${_names[1]} is empty'),
          contains('TorrServer-windows-amd64.exe is not in'),
        ),
      );
      expect(asked, isEmpty);
    });

    test('says "incomplete" when a system was left out on purpose', () {
      put([
        for (final (system, name) in _list)
          if (system != 'ios') name,
      ]);
      final (code, output, asked) = draft(
        systems: [..._systems]..remove('ios'),
      );
      expect(code, 0, reason: output);
      expect(asked.last, endsWith('--title v3.0.0 (incomplete)'));
    });

    test('takes the place of its older drafts alone', () {
      put(_names);
      final (code, output, asked) = draft(
        found: ['7 false v2.9.0', '12 true v3.0.0', '13 true v3.0.0-rc.1'],
      );
      expect(code, 0, reason: output);
      expect(asked.where((call) => call.contains('DELETE')), [
        'api --method DELETE repos/{owner}/{repo}/releases/12',
      ]);
    });

    test('is not made beside a public release of its version, nor when GitHub '
        "doesn't say what there is", () {
      put(_names);
      final (public, said, touched) = draft(
        found: ['12 true v3.0.0', '13 false v3.0.0'],
      );
      expect(public, isNot(0));
      expect(said, contains('v3.0.0 is public already'));
      expect(touched, isEmpty);

      final (unknown, _, asked) = draft(found: null);
      expect(unknown, isNot(0));
      expect(asked, isEmpty);
    });

    test('of a candidate is a pre-release, which no updater offers', () {
      put([for (final name in _names) name.replaceAll('3.0.0', '3.0.0-rc.1')]);
      final (code, output, asked) = draft(version: 'v3.0.0-rc.1');
      expect(code, 0, reason: output);
      expect(asked.first, contains(' --prerelease '));
    });
  }, skip: Platform.isWindows ? 'the script runs on Linux and macOS' : null);
}

/// The names of the files that release.yml's build jobs hand to its last job:
/// the paths of the artifacts named `release-…`, for each entry of the job's
/// matrix.
List<String> _handedOver() {
  final jobs =
      (loadYaml(File('.github/workflows/release.yml').readAsStringSync())
              as YamlMap)['jobs']
          as YamlMap;
  final names = <String>[];
  for (final MapEntry(:key, :value) in jobs.entries) {
    final job = value as YamlMap;
    if (key == 'release' || job['steps'] == null) continue;
    final matrix = (job['strategy'] as YamlMap?)?['matrix'] as YamlMap?;
    final builds = [
      for (final entry in (matrix?['include'] as YamlList?) ?? const [null])
        (entry as YamlMap?) ?? const <Object?, Object?>{},
    ];
    for (final step in job['steps'] as YamlList) {
      final hand = (step as YamlMap)['with'] as YamlMap?;
      if (!'${step['uses']}'.startsWith('actions/upload-artifact@')) continue;
      if (!'${hand!['name']}'.startsWith('release-')) continue;
      expect(hand['if-no-files-found'], 'error', reason: '$key');
      // Anyone who is signed in can load it from the run's page.
      expect(hand['retention-days'], 7, reason: '$key');
      for (final build in builds) {
        for (final path in '${hand['path']}'.trim().split('\n')) {
          names.add(
            path
                .trim()
                .replaceAllMapped(
                  RegExp(r'\$\{\{ matrix\.(\w+) \}\}'),
                  (value) => '${build[value[1]]}',
                )
                .replaceAll(r'${{ needs.version.outputs.version }}', 'v3.0.0')
                // The installer's own name (setup.iss) has no "v".
                .replaceAll('-Setup-*', '-Setup-3.0.0'),
          );
        }
      }
    }
  }
  for (final name in names) {
    // An artifact with files of several folders keeps the folders.
    expect(p.basename(name), name);
  }
  return names;
}

// v2.2.5 to v2.9.0. Linux chose like this up to v2.8.1.

bool _has(String name, String word) => name.toLowerCase().contains(word);
String? _ending(List<String> names, List<String> endings) {
  for (final ending in endings) {
    final name = names.firstWhereOrNull(
      (name) => name.toLowerCase().endsWith(ending),
    );
    if (name != null) return name;
  }
  return null;
}

String? _v225Android(List<String> all, List<String> abis) {
  final names = [
    for (final name in all)
      if (!_has(name, 'debug') && _has(name, 'android')) name,
  ];
  for (final abi in abis) {
    final match = names.firstWhereOrNull((name) => _has(name, abi));
    if (match != null) return match;
  }
  return names.firstWhereOrNull((name) => _has(name, 'universal')) ??
      _ending(names, ['.apk']);
}

String? _v225Desktop(
  List<String> all,
  String system,
  List<List<String>> processors,
  List<String> endings,
  List<String> anyEndings,
) {
  final names = [
    for (final name in all)
      if (!_has(name, 'debug') && _has(name, system)) name,
  ];
  for (final words in processors) {
    final ours = [
      for (final name in names)
        if (words.any((word) => _has(name, word))) name,
    ];
    if (ours.isNotEmpty) return _ending(ours, endings) ?? ours.first;
  }
  return _ending(names, anyEndings);
}

String? _v225Windows(List<String> all, {required bool isArm}) => _v225Desktop(
  all,
  'windows',
  isArm
      ? [
          ['arm64'],
        ]
      : [
          ['x64'],
          ['x86_64', 'amd64'],
        ],
  ['.exe', '.msix', '.zip'],
  ['.exe', '.zip'],
);

String? _v225Mac(List<String> all, String arch) => _v225Desktop(
  all,
  'mac',
  [
    [arch],
    if (arch == 'x86_64') ['x64'],
  ],
  ['.dmg', '.zip'],
  ['.dmg', '.zip'],
);

String? _v225Linux(List<String> all, {required bool isArm}) => _v225Desktop(
  all,
  'linux',
  isArm
      ? [
          ['arm64'],
        ]
      : [
          ['x64'],
          ['x86_64'],
        ],
  ['.appimage', '.deb', '.tar.gz'],
  ['.appimage', '.deb', '.tar.gz'],
);

/// v2.9.0's own choice on Linux: the format it was installed in, by its
/// [ending].
String? _v290Linux(List<String> all, String ending, {required bool isArm}) {
  const arm = ['arm64', 'aarch64'];
  const x64 = ['x64', 'x86_64', 'amd64'];
  bool names(String name, List<String> processors) =>
      processors.any((word) => _has(name, word));
  final linux = [
    for (final name in all)
      if (_has(name, 'linux') && name.toLowerCase().endsWith(ending)) name,
  ];
  return linux.firstWhereOrNull((name) => names(name, isArm ? arm : x64)) ??
      linux.firstWhereOrNull((name) => !names(name, arm) && !names(name, x64));
}
