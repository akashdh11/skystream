import 'dart:convert';
import 'dart:io';

import 'package:yaml/yaml.dart';

/// The actions whose `script:` input is a shell script the job runs, as surely
/// as a step's `run:` is.
const _scriptActions = ['reactivecircus/android-emulator-runner'];

/// [script] without its full-line shell comments: the lines whose first
/// character after any indent is `#`.
String _withoutComments(String script) => [
  for (final line in script.split('\n'))
    if (!line.trimLeft().startsWith('#')) line,
].join('\n');

/// The shell scripts that [job] of the workflow at [workflowPath] runs, in step
/// order: each step's `run:` string, and the `script:` input of an
/// `reactivecircus/android-emulator-runner` step.
///
/// What comes back is commands, so that a comment cannot satisfy a test. The
/// workflow is parsed, which drops its YAML comments, and each script loses its
/// full-line shell comments too: the lines whose first character after any
/// indent is `#`. A line of heredoc text that starts with `#` goes with them. A
/// trailing comment (`cmd # note`) stays, because telling it from a `#` in a
/// quoted string or in `${f#app-}` takes a shell parser.
///
/// A `run:` of `${{ matrix.build }}` comes back as that text: the command it
/// runs is in the matrix, which [matrixPicker] reads.
///
/// [workflowPath] is repo-relative, so run this from the repository root, as
/// `flutter test` does. It throws for a [job] the workflow does not have, so a
/// renamed job fails the test that reads it rather than passing it empty.
List<String> jobRuns(String workflowPath, String job) {
  final workflow = loadYaml(File(workflowPath).readAsStringSync()) as YamlMap;
  final jobs = workflow['jobs'] as YamlMap;
  final body = jobs[job];
  if (body is! YamlMap) {
    throw StateError(
      '$workflowPath has no job "$job"; its jobs are ${jobs.keys.join(', ')}.',
    );
  }
  final scripts = <String>[];
  final steps = body['steps'];
  for (final step in steps is YamlList ? steps : const []) {
    if (step is! YamlMap) continue;
    final run = step['run'];
    if (run != null) scripts.add(_withoutComments(run.toString()));
    final uses = step['uses'];
    if (uses is String && _scriptActions.any(uses.startsWith)) {
      final script = (step['with'] as YamlMap?)?['script'];
      if (script != null) scripts.add(_withoutComments(script.toString()));
    }
  }
  return scripts;
}

/// The script of CI's `changes` job that holds the build matrix: the one that
/// writes each platform's JSON object, whose `"build"` key is the command the
/// `build` job runs for that platform.
///
/// [ciPath] is repo-relative, as for [jobRuns]. It throws unless exactly one
/// script of the job holds the matrix, so a split or a rewrite of the job is
/// noticed by the tests that read it.
String matrixPicker(String ciPath) {
  final holders = [
    for (final run in jobRuns(ciPath, 'changes'))
      if (run.contains('"build":')) run,
  ];
  if (holders.length != 1) {
    throw StateError(
      'Expected one script of the `changes` job in $ciPath to hold the matrix '
      'JSON (a "build" key), found ${holders.length}.',
    );
  }
  return holders.single;
}

/// The matrix entry that [matrixPicker]'s script assigns to the shell variable
/// [name] (`ANDROID`, `MACOS`, `MACOS_X64`, …), decoded: its `"build"`
/// command, its `"out"` folder and the rest.
///
/// The script holds every entry, and macOS and Linux have two each, so a check
/// on one platform's command reads its entry here: a check on `MACOS` cannot
/// be met by `MACOS_X64`. It throws unless the script assigns [name] exactly
/// once.
Map<String, Object?> matrixEntry(String ciPath, String name) {
  final assignments = RegExp(
    "^\\s*${RegExp.escape(name)}='(.*)'\\s*\$",
    multiLine: true,
  ).allMatches(matrixPicker(ciPath)).toList();
  if (assignments.length != 1) {
    throw StateError(
      'Expected the matrix script of $ciPath to assign $name once, found '
      '${assignments.length}.',
    );
  }
  return jsonDecode(assignments.single[1]!) as Map<String, Object?>;
}
