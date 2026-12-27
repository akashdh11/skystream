import 'dart:io';

/// The generators, in the order they run. Run this from the repository root.
const _steps = [
  ['flutter', 'gen-l10n'],
  // The same texts as the app loads them, one language at a time.
  ['dart', 'tool/texts.dart'],
  // `--workspace` builds every member that applies a builder, not only the app.
  // `--delete-conflicting-outputs` is left out: build_runner 2.16.2 removed it
  // and only warns that it was ignored.
  ['dart', 'run', 'build_runner', 'build', '--workspace'],
];

/// Runs each generator, printing its command first, and stops at the first one
/// that fails, exiting with that generator's code.
Future<void> main() async {
  for (final step in _steps) {
    stdout.writeln('\$ ${step.join(' ')}');
    final process = await Process.start(
      step.first,
      step.sublist(1),
      mode: ProcessStartMode.inheritStdio,
      // `flutter` is a .bat file on Windows, which only a shell can start.
      runInShell: Platform.isWindows,
    );
    final code = await process.exitCode;
    if (code != 0) exit(code);
  }
}
