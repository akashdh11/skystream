/// Where our own server for sync and watch parties is comes into a build from
/// outside, and stands nowhere in the repository.
///
/// The address is a variable of the repository, or a secret of it, whichever its
/// owner saved it as: every app has it, so it needs no keeping. A fork has none, so
/// its builds get an empty one, and an app without an address offers neither sync
/// nor parties.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

import '../architecture/support/extension_link_rules.dart'
    show trackedOrNewFiles;
import 'support/workflows.dart';

const _address = r'${{ vars.SKYSTREAM_SERVER || secrets.SKYSTREAM_SERVER }}';

void main() {
  for (final workflow in ['release', 'preview']) {
    for (final job in ['android', 'ios', 'macos', 'windows', 'linux']) {
      test('$workflow, $job: the build takes it from the repository', () {
        final script = jobRuns(
          '.github/workflows/$workflow.yml',
          job,
        ).singleWhere((run) => run.contains('cat > dart-defines.json'));
        final (start, end) = (script.indexOf('{\n'), script.lastIndexOf('}'));
        final defines = jsonDecode(
          script.substring(start, end + 1),
        ) as Map<String, Object?>;
        expect(defines['SKYSTREAM_SERVER'], _address);
      });
    }
  }

  test('a release takes no address that the app could not use', () {
    final release = loadYaml(
      File('.github/workflows/release.yml').readAsStringSync(),
    ) as YamlMap;
    final version = (release['jobs'] as YamlMap)['version'] as YamlMap;
    final check = (version['steps'] as YamlList).cast<YamlMap>().singleWhere(
      (step) => step['name'] == "Check the Server's Address",
    );
    expect((check['env'] as YamlMap)['SERVER'], _address);
    ProcessResult run(String server) => Process.runSync(
      'bash',
      ['-e', '-c', '${check['run']}'],
      environment: {'SERVER': server},
    );
    expect(run('https://sync.example.test').exitCode, 0);
    final none = run('');
    expect(none.exitCode, 0);
    expect(none.stdout, contains('::warning::'));
    for (final server in [
      'https://sync.example.test\n',
      ' https://sync.example.test',
      'https://sync.example.test/',
      'http://sync.example.test',
      'sync.example.test',
    ]) {
      final refused = run(server);
      expect(refused.exitCode, 1, reason: jsonEncode(server));
      expect('${refused.stdout}', isNot(contains('sync.example')));
    }
  }, skip: Platform.isWindows ? 'no bash' : null);

  test('no file of the repository names it', () {
    // A server of ours at Cloudflare, or any address that a build is given but
    // that of this computer, of an emulator's, and of an example.
    final ours = RegExp(r'skystream[\w-]*\.workers\.dev', caseSensitive: false);
    final given = RegExp(
      r'SKYSTREAM_SERVER["\x27]?\s*[=:]\s*["\x27]?https?://([\w.-]+)',
    );
    const notOurs = {'127.0.0.1', '10.0.2.2', 'localhost'};
    final named = <String>[];
    for (final path in trackedOrNewFiles()) {
      final file = File(path);
      // What is larger is a program, a font or a picture.
      if (file.lengthSync() > 2 << 20) continue;
      final text = latin1.decode(file.readAsBytesSync());
      final isNamed =
          ours.hasMatch(text) ||
          given
              .allMatches(text)
              .map((match) => match[1]!)
              .any((host) => !notOurs.contains(host) && !_isExample(host));
      if (isNamed) named.add(path);
    }
    expect(named, isEmpty);
  });
}

/// A host that nobody can have, as tests and guides write one.
bool _isExample(String host) =>
    host.endsWith('.test') ||
    host.endsWith('.invalid') ||
    host.endsWith('.example') ||
    host == 'example.com' ||
    host.endsWith('.example.com');
